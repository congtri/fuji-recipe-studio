import XCTest
@testable import FujiRecipeStudio

final class DomainTests: XCTestCase {

    // MARK: WB Shift mapping (section 15)

    func testWBShiftCoordinateMappingRoundTripsForEveryIntegerPair() {
        for r in -9...9 {
            for b in -9...9 {
                let position = WBShiftMapping.unitPosition(r: r, b: b)
                let mapped = WBShiftMapping.values(fromUnitX: position.x, y: position.y)
                XCTAssertEqual(mapped.r, r, "R round-trip failed for r=\(r), b=\(b)")
                XCTAssertEqual(mapped.b, b, "B round-trip failed for r=\(r), b=\(b)")
            }
        }
    }

    func testWBShiftMappingUsesFivePercentSteps() {
        // Value k sits at 50 + k × 5% from the left (R) and 50 − k × 5% from
        // the top (B), so the 19 × 19 grid has 361 dots.
        for r in -9...9 {
            for b in -9...9 {
                let position = WBShiftMapping.unitPosition(r: r, b: b)
                XCTAssertEqual(position.x, 0.5 + Double(r) * 0.05, accuracy: 1e-12)
                XCTAssertEqual(position.y, 0.5 - Double(b) * 0.05, accuracy: 1e-12)
            }
        }
        XCTAssertEqual(WBShiftMapping.unitPosition(r: -9, b: 9).x, 0.05, accuracy: 1e-12)
        XCTAssertEqual(WBShiftMapping.unitPosition(r: -9, b: 9).y, 0.05, accuracy: 1e-12)
        XCTAssertEqual(WBShiftMapping.unitPosition(r: 9, b: -9).x, 0.95, accuracy: 1e-12)
        XCTAssertEqual(WBShiftMapping.unitPosition(r: 9, b: -9).y, 0.95, accuracy: 1e-12)
    }

    func testWBShiftMappingSelectsNearestDotFromAnyPoint() {
        // Corners and centre.
        let topLeft = WBShiftMapping.values(fromUnitX: 0, y: 0)
        XCTAssertEqual(topLeft.r, -9)
        XCTAssertEqual(topLeft.b, 9)
        let topRight = WBShiftMapping.values(fromUnitX: 1, y: 0)
        XCTAssertEqual(topRight.r, 9)
        XCTAssertEqual(topRight.b, 9)
        let bottomLeft = WBShiftMapping.values(fromUnitX: 0, y: 1)
        XCTAssertEqual(bottomLeft.r, -9)
        XCTAssertEqual(bottomLeft.b, -9)
        let bottomRight = WBShiftMapping.values(fromUnitX: 1, y: 1)
        XCTAssertEqual(bottomRight.r, 9)
        XCTAssertEqual(bottomRight.b, -9)
        let centre = WBShiftMapping.values(fromUnitX: 0.5, y: 0.5)
        XCTAssertEqual(centre.r, 0)
        XCTAssertEqual(centre.b, 0)

        // Every point in a cell around a dot selects that dot.
        for r in -9...9 {
            for b in -9...9 {
                let position = WBShiftMapping.unitPosition(r: r, b: b)
                for dx in [-0.024, 0.0, 0.024] {
                    for dy in [-0.024, 0.0, 0.024] {
                        let mapped = WBShiftMapping.values(
                            fromUnitX: position.x + dx,
                            y: position.y + dy
                        )
                        XCTAssertEqual(mapped.r, r, "r=\(r) b=\(b) dx=\(dx) dy=\(dy)")
                        XCTAssertEqual(mapped.b, b, "r=\(r) b=\(b) dx=\(dx) dy=\(dy)")
                    }
                }
            }
        }

        // The selection square centre is always the selected dot.
        for r in -9...9 {
            for b in -9...9 {
                let position = WBShiftMapping.unitPosition(r: r, b: b)
                let mapped = WBShiftMapping.values(fromUnitX: position.x, y: position.y)
                XCTAssertEqual(mapped.r, r)
                XCTAssertEqual(mapped.b, b)
            }
        }
    }

    func testWBShiftMappingClampsAtEdges() {
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: -5, y: 5).r, -9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 5, y: -5).b, 9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: -5, y: 5).b, -9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 5, y: -5).r, 9)
        // Points just outside the outermost dots still clamp to ±9.
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 0.0, y: 0.5).r, -9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 1.0, y: 0.5).r, 9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 0.5, y: 0.0).b, 9)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 0.5, y: 1.0).b, -9)
        // Rounding at half a step selects the same result as Swift's round().
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 0.525, y: 0.475).r, 1)
        XCTAssertEqual(WBShiftMapping.values(fromUnitX: 0.525, y: 0.475).b, 1)
    }

    // MARK: Shared spacing token and short-window rules

    func testSpacingAreaTokenUsesWindowWidthThreshold() {
        XCTAssertEqual(Spacing.area(forWindowWidth: 1279), 8)
        XCTAssertEqual(Spacing.area(forWindowWidth: 1280), 8)
        XCTAssertEqual(Spacing.area(forWindowWidth: 1439), 8)
        XCTAssertEqual(Spacing.area(forWindowWidth: 1440), 10)
        XCTAssertEqual(Spacing.area(forWindowWidth: 1512), 10)
        XCTAssertEqual(Spacing.area(forWindowWidth: 1920), 10)
        XCTAssertNotEqual(Spacing.area(forWindowWidth: 1440), Spacing.area(forWindowWidth: 1439))
    }

    func testWBShiftPanelShortWindowRules() {
        // Pad side: min(200, 20% of height) below 860 pt; min(220, 22%) otherwise.
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 800), 160, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 859), 171.8, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 860), 189.2, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 900), 198, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 1000), 220, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.padSize(windowHeight: 1080), 220, accuracy: 0.001)

        // Body padding below 860 pt: 10 top / 16 sides / 12 bottom.
        let short = WBShiftPanelLayout.bodyPadding(windowHeight: 800, compact: true)
        XCTAssertEqual(short.top, 10)
        XCTAssertEqual(short.leading, 16)
        XCTAssertEqual(short.bottom, 12)
        XCTAssertEqual(short.trailing, 16)

        // Taller windows keep the previous panel body insets.
        let tallCompact = WBShiftPanelLayout.bodyPadding(windowHeight: 900, compact: true)
        XCTAssertEqual(tallCompact.top, 6)
        XCTAssertEqual(tallCompact.leading, 16)
        XCTAssertEqual(tallCompact.bottom, 8)
        XCTAssertEqual(tallCompact.trailing, 16)

        let tallRegular = WBShiftPanelLayout.bodyPadding(windowHeight: 1080, compact: false)
        XCTAssertEqual(tallRegular.top, 8)
        XCTAssertEqual(tallRegular.leading, 16)
        XCTAssertEqual(tallRegular.bottom, 12)
        XCTAssertEqual(tallRegular.trailing, 16)

        // Panel height = pad stage (pad + 44) + body padding.
        XCTAssertEqual(WBShiftPanelLayout.panelHeight(windowHeight: 800, compact: true), 226, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.panelHeight(windowHeight: 900, compact: true), 256, accuracy: 0.001)
        XCTAssertEqual(WBShiftPanelLayout.panelHeight(windowHeight: 1080, compact: false), 284, accuracy: 0.001)
    }

    // MARK: Editor layout (implementation spec section 15)

    func testRecipeEditorSettingsColumnIsThirtyPercentNarrower() {
        XCTAssertEqual(RecipeEditorLayout.pickerColumnCount, 2)
        let cases: [(innerWidth: CGFloat, gap: CGFloat)] = [
            (1182, 10), // 1440×900 window (Spacing.area = 10)
            (1026, 8),  // 1280×800 window (Spacing.area = 8)
            (1662, 10)  // 1920×1080 window (Spacing.area = 10)
        ]
        for sample in cases {
            let available = sample.innerWidth - sample.gap
            let baseLeft = min(max(400, available * 0.44), 640)
            let baseRight = available - baseLeft
            let widths = RecipeEditorLayout.widths(innerWidth: sample.innerWidth, gap: sample.gap)
            XCTAssertEqual(widths.right, baseRight * 0.70, accuracy: 0.001)
            XCTAssertEqual(widths.left, available - widths.right, accuracy: 0.001)
            XCTAssertEqual(widths.left + widths.right + sample.gap, sample.innerWidth, accuracy: 0.001)
            XCTAssertGreaterThan(widths.left, baseLeft, "The left column expands into the freed width")
        }
    }

    func testWBShiftReadoutUsesAsciiSignsAndThreeSpaces() {
        XCTAssertEqual(ParameterFormatter.wbShiftReadout(r: 3, b: -4), "R: +3   B: -4")
        XCTAssertEqual(ParameterFormatter.wbShiftReadout(r: 0, b: 9), "R: 0   B: +9")
        XCTAssertEqual(ParameterFormatter.wbShiftReadout(r: -9, b: 0), "R: -9   B: 0")
        XCTAssertEqual(ParameterFormatter.signedStep(1), "+1")
        XCTAssertEqual(ParameterFormatter.signedStep(0.5), "+0.5")
        XCTAssertEqual(ParameterFormatter.signedStep(-0.5), "-0.5")
        XCTAssertEqual(ParameterFormatter.signedStep(0), "0")
    }

    // MARK: Support rules (section 5 table)

    private func expectedSupportedKeys(for generation: CameraGeneration) -> Set<ParameterKey> {
        let all = Set(ParameterKey.allCases)
        switch generation {
        case .gen3: // raw generation 1
            return all.subtracting([.clarity, .areaOptimalDRange, .colorChromeFXBlue, .grainSize, .smoothSkin])
        case .gen4: // raw generation 2
            return all.subtracting([.areaOptimalDRange, .smoothSkin])
        case .gen5: // raw generation 3
            return all.subtracting([.areaOptimalDRange])
        case .gen6: // raw generation 4
            return all.subtracting([.dRangePriority])
        }
    }

    func testSupportEvaluationForEveryKeyAndGenerationPair() {
        for generation in CameraGeneration.allCases {
            let expected = expectedSupportedKeys(for: generation)
            for key in ParameterKey.allCases {
                XCTAssertEqual(
                    SupportRules.isSupported(key, on: generation),
                    expected.contains(key),
                    "Unexpected support for \(key.rawValue) on \(generation)"
                )
                XCTAssertEqual(
                    ParameterKey.editorOrder.contains(key),
                    true,
                    "\(key.rawValue) missing from editor order"
                )
            }
        }
    }

    func testEditorOrderContainsEveryKeyExactlyOnce() {
        XCTAssertEqual(ParameterKey.editorOrder.count, ParameterKey.allCases.count)
        XCTAssertEqual(Set(ParameterKey.editorOrder), Set(ParameterKey.allCases))
        XCTAssertEqual(ParameterKey.gridKeys.count, 9)
    }

    func testFilmSimulationAvailability() {
        let gen1Set: Set<FilmSimulation> = [
            .classicChrome, .provia, .velvia, .astia, .proNegHi, .proNegStd,
            .classicNeg, .acros, .monochrome
        ]
        let gen2Set = gen1Set.union([.eternaCinema, .eternaBleachBypass])
        let gen3Set = gen2Set.union([.nostalgicNeg, .realaAce])
        let gen1 = FilmSimulation.allCases.filter { gen1Set.contains($0) }
        let gen2 = FilmSimulation.allCases.filter { gen2Set.contains($0) }
        let gen3 = FilmSimulation.allCases.filter { gen3Set.contains($0) }

        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen3), gen1)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen4), gen2)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen5), gen3)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen6), gen3)

        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.nostalgicNeg, on: .gen4))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.realaAce, on: .gen4))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.eternaCinema, on: .gen3))
        XCTAssertTrue(SupportRules.isFilmSimulationSupported(.realaAce, on: .gen5))
    }

    func testWhiteBalanceAvailability() {
        let all = WhiteBalance.allCases
        let priority: Set<WhiteBalance> = [.autoAmbiancePriority, .autoWhitePriority]
        for generation in CameraGeneration.allCases {
            let expected = generation >= .gen5 ? all : all.filter { !priority.contains($0) }
            XCTAssertEqual(SupportRules.supportedWhiteBalances(on: generation), expected)
            for option in all {
                XCTAssertEqual(
                    SupportRules.isWhiteBalanceSupported(option, on: generation),
                    expected.contains(option)
                )
            }
        }
        XCTAssertEqual(
            SupportRules.options(for: .whiteBalance, on: .gen4)?.contains(WhiteBalance.autoAmbiancePriority.rawValue),
            false
        )
        XCTAssertEqual(
            SupportRules.options(for: .whiteBalance, on: .gen5)?.contains(WhiteBalance.autoAmbiancePriority.rawValue),
            true
        )
    }

    func testPickerOptionsHideUnsupportedValues() {
        XCTAssertEqual(
            SupportRules.options(for: .filmSimulation, on: .gen3),
            [FilmSimulation.classicChrome, .provia, .velvia, .astia, .proNegHi, .proNegStd, .classicNeg, .acros, .monochrome].map(\.rawValue)
        )
        XCTAssertEqual(SupportRules.options(for: .grainSize, on: .gen4), ["Small", "Large"])
        XCTAssertNil(SupportRules.options(for: .clarity, on: .gen4))
        XCTAssertEqual(SupportRules.options(for: .dRangePriority, on: .gen6), ["Off", "Auto", "Weak", "Strong"])
    }

    func testDefaultValuesMatchSpecification() {
        let p = RecipeParameters()
        XCTAssertEqual(p.whiteBalance, .daylight)
        XCTAssertEqual(p.wbShiftR, 3)
        XCTAssertEqual(p.wbShiftB, -4)
        XCTAssertEqual(p.dynamicRange, .dr400)
        XCTAssertEqual(p.dRangePriority, .off)
        XCTAssertEqual(p.areaOptimalDRange, .on)
        XCTAssertEqual(p.highlight, 1)
        XCTAssertEqual(p.shadow, 0)
        XCTAssertEqual(p.color, 2)
        XCTAssertEqual(p.sharpness, -1)
        XCTAssertEqual(p.clarity, -2)
        XCTAssertEqual(p.highISONR, -4)
        XCTAssertEqual(p.monochromaticWC, 0)
        XCTAssertEqual(p.monochromaticMG, 0)
        XCTAssertEqual(p.colorChromeEffect, .strong)
        XCTAssertEqual(p.colorChromeFXBlue, .weak)
        XCTAssertEqual(p.grainRoughness, .weak)
        XCTAssertEqual(p.grainSize, .small)
        XCTAssertEqual(p.smoothSkin, .off)
        XCTAssertEqual(SupportRules.defaultValue(for: .filmSimulation), .filmSimulation(.classicChrome))
        XCTAssertEqual(SupportRules.defaultValue(for: .highlight), .highlight(1))
        XCTAssertEqual(SupportRules.defaultValue(for: .wbShift), .wbShift(r: 3, b: -4))
    }

    func testHighlightShadowTooltipChangesByGeneration() {
        for generation in CameraGeneration.allCases {
            let key = SupportRules.tooltipKey(for: .highlight, on: generation)
            if generation <= .gen4 {
                XCTAssertEqual(key, "tooltip.highlightShadow.legacy")
            } else {
                XCTAssertEqual(key, "tooltip.highlightShadow.modern")
            }
            XCTAssertEqual(SupportRules.tooltipKey(for: .shadow, on: generation), key)
        }
    }

    func testMonochromaticRowVisibility() {
        XCTAssertTrue(SupportRules.showsMonochromaticRow(for: .acros, on: .gen4))
        XCTAssertTrue(SupportRules.showsMonochromaticRow(for: .monochrome, on: .gen3))
        XCTAssertFalse(SupportRules.showsMonochromaticRow(for: .classicChrome, on: .gen4))
        XCTAssertFalse(SupportRules.showsMonochromaticRow(for: .eternaCinema, on: .gen5))
    }

    func testFeatureRowsAreDerivedFromSameSpec() {
        for generation in CameraGeneration.allCases {
            let rows = SupportRules.featureRows(for: generation)
            XCTAssertEqual(Set(rows.supported).intersection(Set(rows.unsupported)), [])
            XCTAssertEqual(Set(rows.supported).union(Set(rows.unsupported)), Set(ParameterKey.allCases))
            XCTAssertEqual(Set(rows.supported), expectedSupportedKeys(for: generation))
        }
    }

    // MARK: RecipeWriter / transfer plan (section 7.4)

    func testWritingDropsUnsupportedKeysAndKeepsSupportedOnesForGen1() throws {
        var params = RecipeParameters()
        params.highlight = 2
        params.clarity = 3
        params.colorChromeFXBlue = .strong
        params.grainSize = .large
        params.smoothSkin = .strong
        params.monochromaticWC = 5

        let plan = try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen3)

        let written = Set(plan.entries.compactMap { entry -> ParameterKey? in
            if case .parameter(let key) = entry.key { return key }
            return nil
        })
        let expectedWritten: Set<ParameterKey> = [
            .highlight, .shadow, .color, .sharpness, .highISONR,
            .filmSimulation, .dynamicRange, .dRangePriority,
            .colorChromeEffect, .grainRoughness, .whiteBalance
        ]
        XCTAssertEqual(written, expectedWritten)
        XCTAssertEqual(plan.entries.count, 13) // 11 keys + WB Shift R/B expanded
        XCTAssertEqual(plan.skipped.map(\.key), [
            .clarity, .monochromaticWC, .monochromaticMG, .areaOptimalDRange,
            .colorChromeFXBlue, .grainSize, .smoothSkin
        ])
        // Unsupported values are removed from the snapshot that is written.
        XCTAssertEqual(plan.sanitizedParameters.clarity, -2)
        XCTAssertEqual(plan.sanitizedParameters.colorChromeFXBlue, .weak)
        XCTAssertEqual(plan.sanitizedParameters.grainSize, .small)
        XCTAssertEqual(plan.sanitizedParameters.smoothSkin, .off)
        XCTAssertEqual(plan.sanitizedParameters.monochromaticWC, 0)
        // Supported values are kept.
        XCTAssertEqual(plan.sanitizedParameters.highlight, 2)
        XCTAssertTrue(plan.isFilmSimulationSupported)
    }

    func testMonochromaticKeysDroppedUnlessFilmIsMonochromatic() throws {
        var params = RecipeParameters()
        params.monochromaticWC = 4
        params.monochromaticMG = -3

        let color = try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)
        let colorKeys = Set(color.entries.map(\.id))
        XCTAssertFalse(colorKeys.contains("monochromaticWC"))
        XCTAssertFalse(colorKeys.contains("monochromaticMG"))
        XCTAssertTrue(color.skipped.contains { $0.key == .monochromaticWC })
        XCTAssertTrue(color.skipped.contains { $0.key == .monochromaticMG })
        XCTAssertEqual(color.sanitizedParameters.monochromaticWC, 0)
        XCTAssertEqual(color.sanitizedParameters.monochromaticMG, 0)

        let acros = try RecipeWriter.plan(parameters: params, filmSimulation: .acros, generation: .gen4)
        let acrosKeys = Set(acros.entries.map(\.id))
        XCTAssertTrue(acrosKeys.contains("monochromaticWC"))
        XCTAssertTrue(acrosKeys.contains("monochromaticMG"))
        XCTAssertFalse(acros.skipped.contains { $0.key == .monochromaticWC })
        XCTAssertEqual(acros.sanitizedParameters.monochromaticWC, 4)
        XCTAssertEqual(acros.sanitizedParameters.monochromaticMG, -3)

        let mono = try RecipeWriter.plan(parameters: params, filmSimulation: .monochrome, generation: .gen3)
        XCTAssertTrue(mono.entries.contains { $0.key == .parameter(.monochromaticWC) })
        XCTAssertTrue(mono.entries.contains { $0.key == .parameter(.monochromaticMG) })
    }

    func testWritingDropsAreaOptimalAndSmoothSkinOnGen2AndUsesAreaOptimalOnGen4() throws {
        let gen2 = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .classicChrome, generation: .gen4)
        XCTAssertTrue(gen2.skipped.contains { $0.key == .areaOptimalDRange })
        XCTAssertTrue(gen2.skipped.contains { $0.key == .smoothSkin })
        XCTAssertFalse(gen2.entries.contains { $0.key == .parameter(.areaOptimalDRange) })
        XCTAssertTrue(gen2.entries.contains { $0.key == .parameter(.dRangePriority) })
        // 6 sliders + film + DR + D-Range Priority + CCE + FXBlue + grain + grainSize + WB + R + B = 16
        XCTAssertEqual(gen2.entries.count, 16)

        let gen3 = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .classicChrome, generation: .gen5)
        XCTAssertFalse(gen3.skipped.contains { $0.key == .smoothSkin })
        XCTAssertTrue(gen3.skipped.contains { $0.key == .areaOptimalDRange })
        XCTAssertTrue(gen3.entries.contains { $0.key == .parameter(.smoothSkin) })
        XCTAssertEqual(gen3.entries.count, 17)

        let gen4 = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .classicChrome, generation: .gen6)
        XCTAssertTrue(gen4.skipped.contains { $0.key == .dRangePriority })
        XCTAssertFalse(gen4.skipped.contains { $0.key == .areaOptimalDRange })
        XCTAssertTrue(gen4.entries.contains { $0.key == .parameter(.areaOptimalDRange) })
        XCTAssertTrue(gen4.entries.contains { $0.key == .parameter(.smoothSkin) })
        XCTAssertEqual(gen4.entries.count, 17)
    }

    func testWritePlanEntriesFollowEditorOrderWithWBShiftExpanded() throws {
        let plan = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .classicChrome, generation: .gen4)
        XCTAssertEqual(plan.entries.map(\.key), [
            .parameter(.highlight), .parameter(.shadow), .parameter(.color),
            .parameter(.sharpness), .parameter(.clarity), .parameter(.highISONR),
            .parameter(.filmSimulation), .parameter(.dynamicRange), .parameter(.dRangePriority),
            .parameter(.colorChromeEffect), .parameter(.colorChromeFXBlue),
            .parameter(.grainRoughness), .parameter(.grainSize),
            .parameter(.whiteBalance), .wbShiftR, .wbShiftB
        ])
        let readouts = Dictionary(uniqueKeysWithValues: plan.entries.map { ($0.id, $0.valueText) })
        XCTAssertEqual(readouts["wbShiftR"], "+3")
        XCTAssertEqual(readouts["wbShiftB"], "-4")
        XCTAssertEqual(readouts["highlight"], "+1")
        XCTAssertEqual(readouts["color"], "+2")
        XCTAssertEqual(readouts["filmSimulation"], "Classic Chrome")
    }

    func testWritingUnsupportedFilmSkipsItAndFallsBack() throws {
        let plan = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .nostalgicNeg, generation: .gen4)
        XCTAssertFalse(plan.isFilmSimulationSupported)
        XCTAssertEqual(plan.writtenFilmSimulation, .classicChrome)
        XCTAssertTrue(plan.skipped.contains { $0.key == .filmSimulation })
        XCTAssertFalse(plan.entries.contains { $0.key == .parameter(.filmSimulation) })
    }

    func testWritingAnOutOfRangeValueThrows() {
        var params = RecipeParameters()
        params.highlight = 9 // spec range is -2...4
        XCTAssertThrowsError(try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)) { error in
            guard case CameraTransportError.writeFailed = error else {
                return XCTFail("Expected writeFailed, got \(error)")
            }
        }

        params = RecipeParameters()
        params.wbShiftR = 12
        params.wbShiftR = 12 // direct stored value bypasses setter clamping
        XCTAssertThrowsError(try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4))
    }

    func testValidateRejectsUnsupportedOption() {
        XCTAssertThrowsError(try RecipeWriter.validate(.whiteBalance(.autoAmbiancePriority), for: .whiteBalance, generation: .gen4)) { error in
            XCTAssertEqual(error as? CameraTransportError, .unsupportedParameter(.whiteBalance))
        }
        XCTAssertNoThrow(try RecipeWriter.validate(.whiteBalance(.autoAmbiancePriority), for: .whiteBalance, generation: .gen5))
    }

    func testUnsupportedWhiteBalanceIsNormalisedInPlan() throws {
        var params = RecipeParameters()
        params.whiteBalance = .autoAmbiancePriority
        let plan = try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)
        XCTAssertEqual(plan.sanitizedParameters.whiteBalance, .daylight)
        let wbEntry = plan.entries.first { $0.key == .parameter(.whiteBalance) }
        XCTAssertEqual(wbEntry?.valueText, "Daylight")
    }

    // MARK: Parameter clamping

    func testRecipeParametersSetterClampsValues() {
        var p = RecipeParameters()
        p.set(.highlight(99), for: .highlight)
        XCTAssertEqual(p.highlight, 4)
        p.set(.color(-50), for: .color)
        XCTAssertEqual(p.color, -4)
        p.set(.wbShift(r: 20, b: -20), for: .wbShift)
        XCTAssertEqual(p.wbShiftR, 9)
        XCTAssertEqual(p.wbShiftB, -9)
        p.set(.clarity(3), for: .clarity)
        XCTAssertEqual(p.clarity, 3)
        // Wrong value kind for key is ignored.
        p.set(.color(1), for: .wbShift)
        XCTAssertEqual(p.wbShiftR, 9)
    }

    func testSliderValueSnapsEverySliderKey() {
        XCTAssertEqual(ParameterValue.sliderValue(0.74, for: .highlight), .highlight(0.5))
        XCTAssertEqual(ParameterValue.sliderValue(2.6, for: .shadow), .shadow(2.5))
        XCTAssertEqual(ParameterValue.sliderValue(2.6, for: .color), .color(3))
        XCTAssertEqual(ParameterValue.sliderValue(-2.2, for: .clarity), .clarity(-2))
        XCTAssertEqual(ParameterValue.sliderValue(4.0, for: .monochromaticWC), .monochromaticWC(4))
    }
}
