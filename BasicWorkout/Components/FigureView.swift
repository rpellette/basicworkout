import SwiftUI

struct FigureView: View {
    let frames: [String]
    var playing: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var hold: Double = 0.55
    var move: Double = 0.65

    private var poses: [Pose] {
        let resolved = frames.map { Library.shared.pose(named: $0) }
        return resolved.isEmpty ? [Library.shared.pose(named: "stand")] : resolved
    }

    var body: some View {
        TimelineView(.animation(paused: !playing || reduceMotion || poses.count < 2)) { context in
            let currentPose = interpolatedPose(at: context.date.timeIntervalSinceReferenceDate)
            Canvas { ctx, size in
                draw(pose: currentPose, in: ctx, size: size)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityLabel("Animated demonstration of the exercise")
    }

    private func interpolatedPose(at time: TimeInterval) -> Pose {
        let list = poses
        guard list.count >= 2, playing, !reduceMotion else {
            return list.first ?? Library.shared.pose(named: "stand")
        }
        let segDuration = max(0.1, hold + move)
        let cycle = segDuration * Double(list.count)
        let tInCycle = time.truncatingRemainder(dividingBy: cycle)
        let positiveT = tInCycle < 0 ? tInCycle + cycle : tInCycle
        let segIndex = Int(positiveT / segDuration) % list.count
        let localT = positiveT - Double(segIndex) * segDuration

        let fromPose = list[segIndex]
        let toPose = list[(segIndex + 1) % list.count]

        if localT <= hold {
            return fromPose
        }
        let rawProgress = min(1.0, max(0.0, (localT - hold) / max(0.01, move)))
        // Smooth easeInOut cubic
        let eased = rawProgress < 0.5
            ? 4 * rawProgress * rawProgress * rawProgress
            : 1 - pow(-2 * rawProgress + 2, 3) / 2
        return Pose.lerp(fromPose, toPose, t: eased)
    }

    private func draw(pose: Pose, in ctx: GraphicsContext, size: CGSize) {
        let side = min(size.width, size.height)
        let pad = side * 0.08
        let usable = side - pad * 2
        let xOff = (size.width - usable) * 0.5
        let yOff = (size.height - usable) * 0.5

        // Map pose coordinates (x: 0..100, y: -8..100) into square viewport
        func pt(_ arr: [Double]) -> CGPoint {
            let x = arr.count > 0 ? arr[0] : 50
            let y = arr.count > 1 ? arr[1] : 50
            return CGPoint(
                x: xOff + (x / 100.0) * usable,
                y: yOff + ((y + 8.0) / 108.0) * usable
            )
        }

        func ptXY(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(
                x: xOff + (x / 100.0) * usable,
                y: yOff + ((y + 8.0) / 108.0) * usable
            )
        }

        let unit = usable / 100.0
        let strokeStyle = StrokeStyle(lineWidth: max(2.0, unit * 5.2), lineCap: .round, lineJoin: .round)
        let backStroke = StrokeStyle(lineWidth: max(1.8, unit * 4.6), lineCap: .round, lineJoin: .round)
        let propStroke = StrokeStyle(lineWidth: max(1.5, unit * 3.0), lineCap: .round, lineJoin: .round)

        // Ground line
        var ground = Path()
        ground.move(to: ptXY(4, 96))
        ground.addLine(to: ptXY(96, 96))
        ctx.stroke(ground, with: .color(.secondary.opacity(0.25)), lineWidth: max(1.0, unit * 1.6))

        // Props
        if let props = pose.props {
            let propColor = Color.secondary.opacity(0.45)
            if let wallX = props.wall {
                var wall = Path()
                wall.move(to: ptXY(wallX, 8))
                wall.addLine(to: ptXY(wallX, 96))
                ctx.stroke(wall, with: .color(propColor), style: propStroke)
            }
            if let barY = props.bar {
                var bar = Path()
                bar.move(to: ptXY(18, barY))
                bar.addLine(to: ptXY(82, barY))
                ctx.stroke(bar, with: .color(propColor), style: propStroke)
            }
            if let bench = props.bench, bench.count >= 3 {
                let bx = bench[0], by = bench[1], bw = bench[2]
                var top = Path()
                top.move(to: ptXY(bx, by))
                top.addLine(to: ptXY(bx + bw, by))
                ctx.stroke(top, with: .color(propColor), style: StrokeStyle(lineWidth: max(2.0, unit * 3.8), lineCap: .round))
                var legs = Path()
                legs.move(to: ptXY(bx + 3, by))
                legs.addLine(to: ptXY(bx + 3, 96))
                legs.move(to: ptXY(bx + bw - 3, by))
                legs.addLine(to: ptXY(bx + bw - 3, 96))
                ctx.stroke(legs, with: .color(propColor.opacity(0.7)), style: StrokeStyle(lineWidth: max(1.5, unit * 2.4), lineCap: .round))
            }
            if let box = props.box, box.count >= 4 {
                let bx = box[0], by = box[1], bw = box[2], bh = box[3]
                let p0 = ptXY(bx, by)
                let p1 = ptXY(bx + bw, by + bh)
                let rect = CGRect(x: p0.x, y: p0.y, width: p1.x - p0.x, height: p1.y - p0.y)
                let rpath = Path(roundedRect: rect, cornerRadius: max(2, unit * 2.2))
                ctx.fill(rpath, with: .color(propColor.opacity(0.28)))
                ctx.stroke(rpath, with: .color(propColor), lineWidth: max(1.5, unit * 2.4))
            }
        }

        let headPt = pt(pose.head)
        let neckPt = pt(pose.neck)
        let hipPt = pt(pose.hip)
        let eA = pt(pose.eA), hA = pt(pose.hA)
        let eB = pt(pose.eB), hB = pt(pose.hB)
        let kA = pt(pose.kA), fA = pt(pose.fA)
        let kB = pt(pose.kB), fB = pt(pose.fB)

        let backColor = Color.primary.opacity(0.32)
        let frontColor = Color.primary
        let accentColor = AppColors.accent

        // Far limbs (B)
        var farArm = Path()
        farArm.move(to: neckPt)
        farArm.addLine(to: eB)
        farArm.addLine(to: hB)
        ctx.stroke(farArm, with: .color(backColor), style: backStroke)

        var farLeg = Path()
        farLeg.move(to: hipPt)
        farLeg.addLine(to: kB)
        farLeg.addLine(to: fB)
        ctx.stroke(farLeg, with: .color(backColor), style: backStroke)

        // Torso / Spine (with optional arch for cat-cow / child's pose)
        var spine = Path()
        spine.move(to: neckPt)
        if let arch = pose.arch, abs(arch) > 0.01 {
            let midX = (neckPt.x + hipPt.x) * 0.5
            let midY = (neckPt.y + hipPt.y) * 0.5 - arch * unit * 1.4
            spine.addQuadCurve(to: hipPt, control: CGPoint(x: midX, y: midY))
        } else {
            spine.addLine(to: hipPt)
        }
        ctx.stroke(spine, with: .color(frontColor), style: StrokeStyle(lineWidth: max(2.2, unit * 6.0), lineCap: .round, lineJoin: .round))

        // Near limbs (A)
        var nearLeg = Path()
        nearLeg.move(to: hipPt)
        nearLeg.addLine(to: kA)
        nearLeg.addLine(to: fA)
        ctx.stroke(nearLeg, with: .color(frontColor), style: strokeStyle)

        var nearArm = Path()
        nearArm.move(to: neckPt)
        nearArm.addLine(to: eA)
        nearArm.addLine(to: hA)
        ctx.stroke(nearArm, with: .color(frontColor), style: strokeStyle)

        // Head
        let headRadius = max(3.0, unit * 6.8)
        let headRect = CGRect(
            x: headPt.x - headRadius,
            y: headPt.y - headRadius,
            width: headRadius * 2,
            height: headRadius * 2
        )
        ctx.fill(Path(ellipseIn: headRect), with: .color(accentColor))
    }
}
