import SwiftUI

/// Coordinate mapping between pointer fractions and integer R/B values
/// (implementation spec section 8.1).
///
/// R and B are integers from -9 to +9. Each step is 5% of the pad width or
/// height: value k sits at 50 + k × 5% from the left (R) and 50 - k × 5% from
/// the top (B). The grid therefore has 19 × 19 = 361 dots.
enum WBShiftMapping {
    static let minimum = -9
    static let maximum = 9
    /// One grid step as a fraction of the pad size.
    static let step: Double = 0.05

    static func clamp(_ value: Int, _ lower: Int = minimum, _ upper: Int = maximum) -> Int {
        min(max(value, lower), upper)
    }

    /// Maps a pointer position (fractions of pad width/height, y down) to the
    /// nearest grid dot.
    static func values(fromUnitX x: Double, y: Double) -> (r: Int, b: Int) {
        let r = clamp(Int(((x - 0.5) / step).rounded()))
        let b = clamp(Int(((0.5 - y) / step).rounded()))
        return (r, b)
    }

    /// Position of the grid dot for (r, b) as fractions of width and height.
    static func unitPosition(r: Int, b: Int) -> (x: Double, y: Double) {
        let x = 0.5 + Double(clamp(r)) * step
        let y = 0.5 - Double(clamp(b)) * step
        return (x, y)
    }
}

/// Static layer of the WB pad: background, four corner gradients, the 19 × 19
/// grid of 361 dots, axis lines and frame border. It is `Equatable` on size
/// only, so SwiftUI does not redraw the dots while the value changes.
struct WBShiftPadBackground: View, Equatable {
    let size: CGSize

    nonisolated static func == (lhs: WBShiftPadBackground, rhs: WBShiftPadBackground) -> Bool {
        lhs.size == rhs.size
    }

    var body: some View {
        Canvas { context, canvasSize in
            let width = canvasSize.width
            let height = canvasSize.height
            guard width > 0, height > 0 else { return }
            let bounds = CGRect(origin: .zero, size: canvasSize)
            let rounded = Path(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 5)

            context.fill(rounded, with: .color(Color.wbFrame))
            context.clip(to: rounded)

            // Four radial corner gradients from the mockup CSS, fading to
            // transparent at about 52% of the diagonal.
            let radius = sqrt(width * width + height * height) * 0.52
            let corners: [(CGPoint, Color)] = [
                (CGPoint(x: 0, y: 0), Color(hex: 0x1BCDB2).opacity(0.48)),         // teal, top-left
                (CGPoint(x: width, y: 0), Color(hex: 0xDC4BAE).opacity(0.48)),     // magenta, top-right
                (CGPoint(x: 0, y: height), Color(hex: 0x59B94C).opacity(0.46)),    // green, bottom-left
                (CGPoint(x: width, y: height), Color(hex: 0xFF9926).opacity(0.52)) // orange, bottom-right
            ]
            for (corner, color) in corners {
                let gradient = Gradient(colors: [color, color.opacity(0)])
                context.fill(
                    Path(bounds),
                    with: .radialGradient(
                        gradient,
                        center: corner,
                        startRadius: 0,
                        endRadius: radius
                    )
                )
            }

            // 1 pt white axis lines at 70% opacity through the centre.
            var axes = Path()
            axes.move(to: CGPoint(x: width / 2, y: 0))
            axes.addLine(to: CGPoint(x: width / 2, y: height))
            axes.move(to: CGPoint(x: 0, y: height / 2))
            axes.addLine(to: CGPoint(x: width, y: height / 2))
            context.stroke(axes, with: .color(Color.white.opacity(0.7)), lineWidth: 1)

            // 19 × 19 = 361 white 3 × 3 pt square dots, one per integer pair.
            let dot: CGFloat = 3
            for r in WBShiftMapping.minimum...WBShiftMapping.maximum {
                for b in WBShiftMapping.minimum...WBShiftMapping.maximum {
                    let position = WBShiftMapping.unitPosition(r: r, b: b)
                    let cx = CGFloat(position.x) * width
                    let cy = CGFloat(position.y) * height
                    let rect = CGRect(x: cx - dot / 2, y: cy - dot / 2, width: dot, height: dot)
                    context.fill(Path(rect), with: .color(Color.white))
                }
            }

            // 1 pt frame border on top.
            context.stroke(rounded, with: .color(Color.wbFrameBorder), lineWidth: 1)
        }
        .frame(width: size.width, height: size.height)
        .accessibilityHidden(true)
    }
}

/// Interactive WB Shift pad. The static background is drawn once per size;
/// only the 5%-wide selection square moves when the value changes.
struct WBShiftPadView: View {
    let size: CGFloat
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool

    private static let cornerRadius: CGFloat = 5

    private var selectionPosition: CGPoint {
        let params = appState.currentRecipe.parameters
        let position = WBShiftMapping.unitPosition(r: params.wbShiftR, b: params.wbShiftB)
        return CGPoint(x: CGFloat(position.x) * size, y: CGFloat(position.y) * size)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            WBShiftPadBackground(size: CGSize(width: size, height: size))
                .equatable()
            selectionSquare(side: size * CGFloat(WBShiftMapping.step))
                .position(selectionPosition)
                .animation(
                    reduceMotion ? nil : .easeOut(duration: 0.11),
                    value: selectionPosition
                )
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    isFocused = true
                    updateValues(at: value.location)
                }
        )
        .simultaneousGesture(
            TapGesture().onEnded { isFocused = true }
        )
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .overlay {
            if isFocused {
                focusRing
                    .allowsHitTesting(false)
            }
        }
        .onKeyPress(phases: .down) { press in
            handleKey(press)
        }
        .accessibilityRepresentation {
            VStack {
                Slider(
                    value: Binding(
                        get: { Double(appState.currentRecipe.parameters.wbShiftR) },
                        set: { newValue in
                            let b = appState.currentRecipe.parameters.wbShiftB
                            appState.setWBShift(r: Int(newValue.rounded()), b: b)
                        }
                    ),
                    in: -9...9,
                    step: 1
                ) {
                    Text(L("param.wbShiftR.label"))
                }
                .accessibilityLabel(Text(L("param.wbShiftR.label")))
                .accessibilityValue(Text(ParameterFormatter.signedInt(appState.currentRecipe.parameters.wbShiftR)))
                .accessibilityIdentifier("editor.wbPad.r")

                Slider(
                    value: Binding(
                        get: { Double(appState.currentRecipe.parameters.wbShiftB) },
                        set: { newValue in
                            let r = appState.currentRecipe.parameters.wbShiftR
                            appState.setWBShift(r: r, b: Int(newValue.rounded()))
                        }
                    ),
                    in: -9...9,
                    step: 1
                ) {
                    Text(L("param.wbShiftB.label"))
                }
                .accessibilityLabel(Text(L("param.wbShiftB.label")))
                .accessibilityValue(Text(ParameterFormatter.signedInt(appState.currentRecipe.parameters.wbShiftB)))
                .accessibilityIdentifier("editor.wbPad.b")
            }
        }
    }

    /// Square exactly one grid step (5% of the pad) wide, centred on the
    /// selected dot. White 1 pt stroke with a 1 pt dark outer ring, no fill.
    private func selectionSquare(side: CGFloat) -> some View {
        ZStack {
            Rectangle()
                .strokeBorder(Color.black.opacity(0.55), lineWidth: 1)
                .frame(width: side + 2, height: side + 2)
            Rectangle()
                .strokeBorder(Color.white, lineWidth: 1)
                .frame(width: side, height: side)
        }
        .allowsHitTesting(false)
    }

    /// 2 pt white ring next to the pad with a 2 pt accent outer ring.
    private var focusRing: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Self.cornerRadius + 2, style: .continuous)
                .strokeBorder(Color.white, lineWidth: 2)
                .padding(-2)
            RoundedRectangle(cornerRadius: Self.cornerRadius + 4, style: .continuous)
                .strokeBorder(Color.accent, lineWidth: 2)
                .padding(-4)
        }
    }

    private func updateValues(at location: CGPoint) {
        guard size > 0 else { return }
        let x = min(max(Double(location.x / size), 0), 1)
        let y = min(max(Double(location.y / size), 0), 1)
        let mapped = WBShiftMapping.values(fromUnitX: x, y: y)
        appState.setWBShift(r: mapped.r, b: mapped.b)
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let step = press.modifiers.contains(.shift) ? 3 : 1
        switch press.key {
        case .upArrow:
            appState.nudgeWBShift(dr: 0, db: 1, step: step)
        case .downArrow:
            appState.nudgeWBShift(dr: 0, db: -1, step: step)
        case .rightArrow:
            appState.nudgeWBShift(dr: 1, db: 0, step: step)
        case .leftArrow:
            appState.nudgeWBShift(dr: -1, db: 0, step: step)
        default:
            return .ignored
        }
        return .handled
    }
}

/// Pad plus its 22 pt label margin. The stage is `padSize + 44 pt` on each
/// side, with the pad inset 22 pt and labels B / Y / C / R outside the frame.
struct WBShiftPadStage: View {
    let size: CGFloat
    static let margin: CGFloat = 22

    var body: some View {
        ZStack {
            WBShiftPadView(size: size)
        }
        .frame(width: size + Self.margin * 2, height: size + Self.margin * 2)
        .overlay(alignment: .top) { label("B").padding(.top, 3) }
        .overlay(alignment: .bottom) { label("Y").padding(.bottom, 3) }
        .overlay(alignment: .leading) { label("C").padding(.leading, 6) }
        .overlay(alignment: .trailing) { label("R").padding(.trailing, 6) }
    }

    /// Labels sit in the 22 pt margin outside the pad frame.
    private func label(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(Color(hex: 0x606976))
            .fixedSize()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
