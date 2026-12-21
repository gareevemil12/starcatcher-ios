import UIKit
import AudioToolbox

/// Игра «Звёздный дождь»: лови падающие звёздочки пальчиком.
/// Всё рисуется кодом (Core Graphics), без картинок и сторонних библиотек.
final class GameView: UIView {

    // MARK: - Состояние игры

    private enum Phase {
        case menu
        case playing
        case finished
    }

    private struct Star {
        var x: CGFloat
        var y: CGFloat
        var radius: CGFloat
        var speed: CGFloat
        var golden: Bool
        var angle: CGFloat
        var spin: CGFloat
        var drift: CGFloat
    }

    private struct Particle {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var life: CGFloat
        var maxLife: CGFloat
        var size: CGFloat
        var r: CGFloat
        var g: CGFloat
        var b: CGFloat
    }

    private struct BgStar {
        var x: CGFloat
        var y: CGFloat
        var size: CGFloat
        var phase: CGFloat
        var speed: CGFloat
        var alpha: CGFloat
    }

    private static let roundTime: CGFloat = 60
    private static let bestKey = "bestScore"

    private var phase: Phase = .menu
    private var stars: [Star] = []
    private var particles: [Particle] = []
    private var bgStars: [BgStar] = []
    private var bgSeedSize: CGSize = .zero

    private var score = 0
    private var timeLeft: CGFloat = GameView.roundTime
    private var spawnCooldown: CGFloat = 0.1
    private var clock: CGFloat = 0
    private var lastTimestamp: CFTimeInterval = 0
    private var shownSeconds = -1
    private var link: CADisplayLink?

    // MARK: - UI

    private let scoreLabel = UILabel()
    private let timeLabel = UILabel()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let button = UIButton(type: .system)

    // MARK: - Звук и тактильность

    private var popSound: SystemSoundID = 0
    private var goldSound: SystemSoundID = 0
    private let tapHaptic = UIImpactFeedbackGenerator(style: .medium)

    // MARK: - Инициализация

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = UIColor(red: 0.07, green: 0.06, blue: 0.20, alpha: 1)
        contentMode = .redraw

        popSound = loadSound("pop")
        goldSound = loadSound("gold")

        setupLabels()
        applyPhase(.menu)
        seedBackground()

        let display = CADisplayLink(target: self, selector: #selector(step(_:)))
        display.add(to: .main, forMode: .common)
        link = display
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) не используется")
    }

    deinit {
        link?.invalidate()
        if popSound != 0 { AudioServicesDisposeSystemSoundID(popSound) }
        if goldSound != 0 { AudioServicesDisposeSystemSoundID(goldSound) }
    }

    private func loadSound(_ name: String) -> SystemSoundID {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return 0 }
        var id: SystemSoundID = 0
        if AudioServicesCreateSystemSoundID(url as CFURL, &id) != kAudioServicesNoError {
            return 0
        }
        return id
    }

    private func setupLabels() {
        scoreLabel.font = .systemFont(ofSize: 32, weight: .heavy)
        scoreLabel.textColor = .white
        scoreLabel.textAlignment = .left
        addSubview(scoreLabel)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 32, weight: .heavy)
        timeLabel.textColor = .white
        timeLabel.textAlignment = .right
        addSubview(timeLabel)

        titleLabel.font = .systemFont(ofSize: 44, weight: .heavy)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 0
        titleLabel.layer.shadowColor = UIColor.black.cgColor
        titleLabel.layer.shadowOpacity = 0.35
        titleLabel.layer.shadowOffset = CGSize(width: 0, height: 4)
        titleLabel.layer.shadowRadius = 8
        addSubview(titleLabel)

        subtitleLabel.font = .systemFont(ofSize: 23, weight: .semibold)
        subtitleLabel.textColor = UIColor.white.withAlphaComponent(0.9)
        subtitleLabel.textAlignment = .center
        subtitleLabel.numberOfLines = 0
        subtitleLabel.layer.shadowColor = UIColor.black.cgColor
        subtitleLabel.layer.shadowOpacity = 0.35
        subtitleLabel.layer.shadowOffset = CGSize(width: 0, height: 3)
        subtitleLabel.layer.shadowRadius = 6
        addSubview(subtitleLabel)

        button.titleLabel?.font = .systemFont(ofSize: 30, weight: .heavy)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = UIColor(red: 1.0, green: 0.48, blue: 0.30, alpha: 1)
        button.layer.cornerRadius = 38
        button.layer.shadowColor = UIColor.black.cgColor
        button.layer.shadowOpacity = 0.32
        button.layer.shadowOffset = CGSize(width: 0, height: 7)
        button.layer.shadowRadius = 12
        button.addTarget(self, action: #selector(buttonTapped), for: .touchUpInside)
        button.addTarget(self, action: #selector(buttonDown), for: .touchDown)
        button.addTarget(self, action: #selector(buttonUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        addSubview(button)
    }

    // MARK: - Раскладка

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }

        if bgSeedSize != bounds.size {
            bgSeedSize = bounds.size
            seedBackground()
        }

        let top = max(safeAreaInsets.top, 14)
        scoreLabel.frame = CGRect(x: 22, y: top + 4, width: 180, height: 46)
        timeLabel.frame = CGRect(x: w - 152, y: top + 4, width: 130, height: 46)

        titleLabel.frame = CGRect(x: 22, y: h * 0.19, width: w - 44, height: 116)
        subtitleLabel.frame = CGRect(x: 22, y: h * 0.19 + 118, width: w - 44, height: 72)

        let bw: CGFloat = 250
        let bh: CGFloat = 74
        button.frame = CGRect(x: (w - bw) / 2, y: h * 0.63, width: bw, height: bh)
    }

    // MARK: - Фазы игры

    private func applyPhase(_ newPhase: Phase) {
        phase = newPhase
        switch newPhase {
        case .menu:
            scoreLabel.isHidden = true
            timeLabel.isHidden = true
            titleLabel.isHidden = false
            subtitleLabel.isHidden = false
            button.isHidden = false
            titleLabel.text = "Звёздный дождь"
            subtitleLabel.text = "Лови звёздочки пальчиком!\nЗолотая звёздочка — сразу 5 очков"
            button.setTitle("Играть", for: .normal)
        case .playing:
            scoreLabel.isHidden = false
            timeLabel.isHidden = false
            titleLabel.isHidden = true
            subtitleLabel.isHidden = true
            button.isHidden = true
            updateScoreLabel()
            shownSeconds = -1
            updateTimeLabel()
        case .finished:
            scoreLabel.isHidden = true
            timeLabel.isHidden = true
            titleLabel.isHidden = false
            subtitleLabel.isHidden = false
            button.isHidden = false
            let best = max(UserDefaults.standard.integer(forKey: GameView.bestKey), score)
            titleLabel.text = "Молодец!"
            subtitleLabel.text = "Поймано звёзд: \(score)\nРекорд: \(best)"
            button.setTitle("Ещё раз", for: .normal)
        }
        setNeedsLayout()
        setNeedsDisplay()
    }

    private func startGame() {
        score = 0
        timeLeft = GameView.roundTime
        stars.removeAll()
        particles.removeAll()
        spawnCooldown = 0.15
        tapHaptic.prepare()
        applyPhase(.playing)
        playRandomSpawnBurst()
    }

    private func playRandomSpawnBurst() {
        // Пара звёздочек уже в пути, чтобы игра началась сразу
        for i in 0..<2 {
            let radius = CGFloat.random(in: 27...34)
            let w = bounds.width > 0 ? bounds.width : 390
            let x = CGFloat.random(in: radius + 16 ... max(radius + 17, w - radius - 16))
            stars.append(Star(x: x,
                              y: -radius - 30 - CGFloat(i) * 160,
                              radius: radius,
                              speed: CGFloat.random(in: 130...170),
                              golden: false,
                              angle: CGFloat.random(in: 0...(.pi * 2)),
                              spin: CGFloat.random(in: -1.1...1.1),
                              drift: CGFloat.random(in: -18...18)))
        }
    }

    private func finishGame() {
        let best = max(UserDefaults.standard.integer(forKey: GameView.bestKey), score)
        UserDefaults.standard.set(best, forKey: GameView.bestKey)
        let notify = UINotificationFeedbackGenerator()
        notify.notificationOccurred(.success)
        spawnCooldown = 0.5
        stars.removeAll()
        applyPhase(.finished)
    }

    @objc private func buttonTapped() {
        startGame()
    }

    @objc private func buttonDown() {
        UIView.animate(withDuration: 0.1) {
            self.button.transform = CGAffineTransform(scaleX: 0.94, y: 0.94)
        }
    }

    @objc private func buttonUp() {
        UIView.animate(withDuration: 0.15) {
            self.button.transform = .identity
        }
    }

    // MARK: - Игровой цикл

    @objc private func step(_ display: CADisplayLink) {
        let now = display.timestamp
        if lastTimestamp == 0 { lastTimestamp = now }
        var dt = CGFloat(now - lastTimestamp)
        lastTimestamp = now
        if dt < 0 { dt = 0 }
        if dt > 0.05 { dt = 0.05 }
        clock += dt

        if phase == .playing {
            timeLeft -= dt
            if timeLeft <= 0 {
                timeLeft = 0
                updateTimeLabel()
                updateStarsAndParticles(dt: dt)
                finishGame()
                return
            }
            updateTimeLabel()
            spawnCooldown -= dt
            if spawnCooldown <= 0 {
                spawnGameStar()
                spawnCooldown = nextSpawnInterval()
            }
        } else {
            spawnCooldown -= dt
            if spawnCooldown <= 0 {
                spawnDecorStar()
                spawnCooldown = CGFloat.random(in: 0.45...0.95)
            }
        }

        updateStarsAndParticles(dt: dt)
        setNeedsDisplay()
    }

    private func nextSpawnInterval() -> CGFloat {
        let progress = max(0, min(1, 1 - timeLeft / GameView.roundTime))
        let base = 0.82 - progress * 0.42
        return max(0.30, base * CGFloat.random(in: 0.75...1.2))
    }

    private func spawnGameStar() {
        let w = bounds.width > 0 ? bounds.width : 390
        let radius = CGFloat.random(in: 27...36)
        let goldenChance = CGFloat.random(in: 0...1) < 0.12
        let r = goldenChance ? radius * 0.9 : radius
        let x = CGFloat.random(in: r + 16 ... max(r + 17, w - r - 16))
        let progress = max(0, min(1, 1 - timeLeft / GameView.roundTime))
        let speed = CGFloat.random(in: 130...180) + progress * 120
        stars.append(Star(x: x,
                          y: -r - 30,
                          radius: r,
                          speed: speed,
                          golden: goldenChance,
                          angle: CGFloat.random(in: 0...(.pi * 2)),
                          spin: CGFloat.random(in: -1.6...1.6),
                          drift: CGFloat.random(in: -30...30)))
    }

    private func spawnDecorStar() {
        let w = bounds.width > 0 ? bounds.width : 390
        let r = CGFloat.random(in: 13...22)
        let x = CGFloat.random(in: r + 10 ... max(r + 11, w - r - 10))
        stars.append(Star(x: x,
                          y: -r - 20,
                          radius: r,
                          speed: CGFloat.random(in: 38...74),
                          golden: false,
                          angle: CGFloat.random(in: 0...(.pi * 2)),
                          spin: CGFloat.random(in: -0.8...0.8),
                          drift: CGFloat.random(in: -12...12)))
    }

    private func updateStarsAndParticles(dt: CGFloat) {
        let limitY = bounds.height + 60
        var alive: [Star] = []
        alive.reserveCapacity(stars.count)
        for var s in stars {
            s.y += s.speed * dt
            s.x += s.drift * dt
            s.angle += s.spin * dt
            if s.y - s.radius * 2 <= limitY {
                if s.x < s.radius {
                    s.x = s.radius
                    s.drift = abs(s.drift)
                } else if s.x > bounds.width - s.radius {
                    s.x = bounds.width - s.radius
                    s.drift = -abs(s.drift)
                }
                alive.append(s)
            }
        }
        stars = alive

        if !particles.isEmpty {
            var left: [Particle] = []
            left.reserveCapacity(particles.count)
            for var p in particles {
                p.life -= dt
                if p.life > 0 {
                    p.x += p.vx * dt
                    p.y += p.vy * dt
                    p.vy += 240 * dt
                    p.vx *= 0.985
                    left.append(p)
                }
            }
            particles = left
        }
    }

    // MARK: - Касания

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard phase == .playing else { return }
        for touch in touches {
            catchStar(near: touch.location(in: self))
        }
    }

    private func catchStar(near point: CGPoint) {
        var bestIndex = -1
        var bestDistance = CGFloat.greatestFiniteMagnitude
        for (index, s) in stars.enumerated() {
            let dx = point.x - s.x
            let dy = point.y - s.y
            let distance = (dx * dx + dy * dy).squareRoot()
            let reach = max(s.radius * 1.55, 46)
            if distance <= reach && distance < bestDistance {
                bestDistance = distance
                bestIndex = index
            }
        }
        guard bestIndex >= 0 else { return }

        let star = stars.remove(at: bestIndex)
        let gain = star.golden ? 5 : 1
        score += gain
        updateScoreLabel()
        popScoreLabel()
        burst(at: CGPoint(x: star.x, y: star.y), golden: star.golden)
        floatGain(gain, at: CGPoint(x: star.x, y: star.y - 10))

        let sound = star.golden ? goldSound : popSound
        if sound != 0 { AudioServicesPlaySystemSound(sound) }
        tapHaptic.impactOccurred()
        tapHaptic.prepare()
    }

    private func updateScoreLabel() {
        scoreLabel.text = "★ \(score)"
    }

    private func updateTimeLabel() {
        let seconds = max(0, Int(ceil(timeLeft)))
        guard seconds != shownSeconds else { return }
        shownSeconds = seconds
        timeLabel.text = "⏱ \(seconds)"
        if seconds <= 10 {
            timeLabel.textColor = UIColor(red: 1.0, green: 0.45, blue: 0.45, alpha: 1)
        } else {
            timeLabel.textColor = .white
        }
    }

    private func popScoreLabel() {
        scoreLabel.transform = CGAffineTransform(scaleX: 1.16, y: 1.16)
        UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseOut], animations: {
            self.scoreLabel.transform = .identity
        })
    }

    private func burst(at point: CGPoint, golden: Bool) {
        let count = golden ? 26 : 15
        for _ in 0..<count {
            let angle = CGFloat.random(in: 0...(2 * .pi))
            let speed = CGFloat.random(in: 90...(golden ? 360 : 280))
            let life = CGFloat.random(in: 0.45...0.85)
            let goldenColor = golden && Bool.random()
            let r: CGFloat = goldenColor ? 1.0 : 1.0
            let g: CGFloat = goldenColor ? 0.75 : 0.93
            let b: CGFloat = goldenColor ? 0.25 : 0.55
            particles.append(Particle(x: point.x,
                                      y: point.y,
                                      vx: cos(angle) * speed,
                                      vy: sin(angle) * speed,
                                      life: life,
                                      maxLife: life,
                                      size: CGFloat.random(in: 3.5...8.5),
                                      r: r,
                                      g: g,
                                      b: b))
        }
    }

    private func floatGain(_ gain: Int, at point: CGPoint) {
        let label = UILabel(frame: CGRect(x: point.x - 45, y: point.y - 20, width: 90, height: 40))
        label.text = "+\(gain)"
        label.textAlignment = .center
        label.font = .systemFont(ofSize: gain > 1 ? 36 : 28, weight: .heavy)
        label.textColor = gain > 1 ? UIColor(red: 1.0, green: 0.80, blue: 0.20, alpha: 1) : .white
        label.layer.shadowColor = UIColor.black.cgColor
        label.layer.shadowOpacity = 0.35
        label.layer.shadowOffset = CGSize(width: 0, height: 2)
        label.layer.shadowRadius = 4
        addSubview(label)
        UIView.animate(withDuration: 0.7, delay: 0, options: [.curveEaseOut], animations: {
            label.center.y -= 58
            label.alpha = 0
        }, completion: { _ in
            label.removeFromSuperview()
        })
    }

    // MARK: - Отрисовка

    private func seedBackground() {
        bgStars.removeAll()
        let w = max(bounds.width, 320)
        let h = max(bounds.height, 480)
        let count = 64
        for _ in 0..<count {
            bgStars.append(BgStar(x: CGFloat.random(in: 0...w),
                                  y: CGFloat.random(in: 0...h),
                                  size: CGFloat.random(in: 1.2...3.4),
                                  phase: CGFloat.random(in: 0...(2 * .pi)),
                                  speed: CGFloat.random(in: 0.6...1.8),
                                  alpha: CGFloat.random(in: 0.35...0.95)))
        }
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }

        // Небо: градиент от тёмно-синего к фиолетовому
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [
            UIColor(red: 0.05, green: 0.05, blue: 0.19, alpha: 1).cgColor,
            UIColor(red: 0.16, green: 0.08, blue: 0.34, alpha: 1).cgColor,
            UIColor(red: 0.36, green: 0.13, blue: 0.46, alpha: 1).cgColor
        ] as CFArray
        let locations: [CGFloat] = [0, 0.58, 1]
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations) {
            ctx.drawLinearGradient(gradient,
                                   start: CGPoint(x: 0, y: 0),
                                   end: CGPoint(x: 0, y: h),
                                   options: [])
        }

        // Мерцающие далёкие звёздочки
        for b in bgStars {
            let twinkle = 0.55 + 0.45 * abs(sin(clock * b.speed + b.phase))
            ctx.setFillColor(UIColor(red: 1, green: 1, blue: 0.92, alpha: b.alpha * twinkle).cgColor)
            ctx.fillEllipse(in: CGRect(x: b.x - b.size / 2,
                                       y: b.y - b.size / 2,
                                       width: b.size,
                                       height: b.size))
        }

        // Падающие звёздочки
        for s in stars {
            drawStar(ctx, star: s)
        }

        // Частицы от пойманных звёзд
        if !particles.isEmpty {
            for p in particles {
                let t = max(0, min(1, p.life / p.maxLife))
                let size = p.size * (0.4 + 0.6 * t)
                ctx.setFillColor(UIColor(red: p.r, green: p.g, blue: p.b, alpha: t).cgColor)
                ctx.fillEllipse(in: CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size))
            }
        }
    }

    private func drawStar(_ ctx: CGContext, star: Star) {
        let path = starPath(cx: star.x, cy: star.y, radius: star.radius, angle: star.angle)
        let fill: UIColor
        if star.golden {
            fill = UIColor(red: 1.0, green: 0.72, blue: 0.18, alpha: 1)
        } else {
            fill = UIColor(red: 1.0, green: 0.90, blue: 0.42, alpha: 1)
        }

        // Мягкое свечение
        ctx.saveGState()
        ctx.setShadow(offset: .zero,
                      blur: star.golden ? 26 : 16,
                      color: (star.golden
                              ? UIColor(red: 1.0, green: 0.62, blue: 0.10, alpha: 0.9)
                              : UIColor(red: 1.0, green: 0.86, blue: 0.30, alpha: 0.75)).cgColor)
        ctx.addPath(path.cgPath)
        ctx.setFillColor(fill.cgColor)
        ctx.fillPath()
        ctx.restoreGState()

        // Светлая серединка
        let core = starPath(cx: star.x - star.radius * 0.10,
                            cy: star.y - star.radius * 0.12,
                            radius: star.radius * 0.46,
                            angle: star.angle)
        ctx.addPath(core.cgPath)
        ctx.setFillColor(UIColor(red: 1.0, green: 0.98, blue: 0.78, alpha: 0.55).cgColor)
        ctx.fillPath()

        // Блик
        let shineSize = star.radius * 0.22
        ctx.setFillColor(UIColor.white.withAlphaComponent(0.75).cgColor)
        ctx.fillEllipse(in: CGRect(x: star.x - star.radius * 0.36,
                                   y: star.y - star.radius * 0.42,
                                   width: shineSize,
                                   height: shineSize))

        // Золотая звёздочка дополнительно искрится лучиками
        if star.golden {
            ctx.saveGState()
            ctx.setStrokeColor(UIColor(red: 1.0, green: 0.86, blue: 0.40, alpha: 0.55).cgColor)
            ctx.setLineWidth(2)
            ctx.setLineCap(.round)
            for i in 0..<4 {
                let a = star.angle * 0.6 + CGFloat(i) * .pi / 2
                let inner = star.radius * 1.25
                let outer = star.radius * (i % 2 == 0 ? 1.65 : 1.48)
                ctx.move(to: CGPoint(x: star.x + cos(a) * inner, y: star.y + sin(a) * inner))
                ctx.addLine(to: CGPoint(x: star.x + cos(a) * outer, y: star.y + sin(a) * outer))
            }
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private func starPath(cx: CGFloat, cy: CGFloat, radius: CGFloat, angle: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        let inner = radius * 0.46
        let points = 10
        for i in 0..<points {
            let r = i % 2 == 0 ? radius : inner
            let a = angle - .pi / 2 + CGFloat(i) * .pi / CGFloat(points / 2)
            let px = cx + cos(a) * r
            let py = cy + sin(a) * r
            if i == 0 {
                path.move(to: CGPoint(x: px, y: py))
            } else {
                path.addLine(to: CGPoint(x: px, y: py))
            }
        }
        path.close()
        return path
    }
}
