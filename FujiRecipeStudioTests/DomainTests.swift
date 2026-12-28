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

    func testPreviewImageFitContainsCommonAspectRatiosWithoutCroppingOrDistortion() {
        let resolutions: [(name: String, width: CGFloat, height: CGFloat)] = [
            ("3:2", 6000, 4000),
            ("4:3", 4000, 3000),
            ("16:9", 3840, 2160),
            ("1:1", 3000, 3000),
            ("9:16", 2160, 3840),
            ("5:4", 5000, 4000)
        ]
        let containers: [CGSize] = [
            CGSize(width: 587, height: 377),   // default editor preview area
            CGSize(width: 720, height: 400),
            CGSize(width: 320, height: 480),
            CGSize(width: 600, height: 600),
            CGSize(width: 280, height: 200)
        ]

        for resolution in resolutions {
            let aspect = resolution.width / resolution.height
            for container in containers {
                let fitted = PreviewImageFit.fittedSize(container: container, sourceAspect: aspect)
                XCTAssertGreaterThan(fitted.width, 0, resolution.name)
                XCTAssertGreaterThan(fitted.height, 0, resolution.name)
                XCTAssertLessThanOrEqual(fitted.width, container.width + 0.001, "\(resolution.name) overflows width")
                XCTAssertLessThanOrEqual(fitted.height, container.height + 0.001, "\(resolution.name) overflows height")
                XCTAssertEqual(fitted.width / fitted.height, aspect, accuracy: 0.0001,
                               "\(resolution.name) aspect changed in \(container)")
                let touchesWidth = abs(fitted.width - container.width) < 0.001
                let touchesHeight = abs(fitted.height - container.height) < 0.001
                XCTAssertTrue(touchesWidth || touchesHeight,
                              "\(resolution.name) should fit to one container edge in \(container)")
            }
        }

        // Portrait images letterbox left/right in a landscape area; landscape
        // images letterbox top/bottom in a portrait area.
        let portrait = PreviewImageFit.fittedSize(container: CGSize(width: 720, height: 400), sourceAspect: 9.0 / 16.0)
        XCTAssertEqual(portrait.height, 400, accuracy: 0.001)
        XCTAssertEqual(portrait.width, 225, accuracy: 0.001)

        let landscape = PreviewImageFit.fittedSize(container: CGSize(width: 320, height: 480), sourceAspect: 16.0 / 9.0)
        XCTAssertEqual(landscape.width, 320, accuracy: 0.001)
        XCTAssertEqual(landscape.height, 180, accuracy: 0.001)

        let fallback = PreviewImageFit.fittedSize(container: CGSize(width: 320, height: 200), sourceAspect: 0)
        XCTAssertEqual(fallback.width / fallback.height, 1.6, accuracy: 0.0001)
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
        case .gen2: // raw generation 0 (X-T1)
            return all.subtracting([
                .dRangePriority, .areaOptimalDRange, .clarity,
                .monochromaticWC, .monochromaticMG,
                .colorChromeEffect, .colorChromeFXBlue,
                .grainRoughness, .grainSize, .smoothSkin
            ])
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
        let xt1Set: Set<FilmSimulation> = [
            .classicChrome, .provia, .velvia, .astia, .proNegHi, .proNegStd, .monochrome
        ]
        let gen3Set = xt1Set.union([.classicNeg, .acros])
        let gen4Set = gen3Set.union([.eternaCinema, .eternaBleachBypass])
        let gen5Set = gen4Set.union([.nostalgicNeg, .realaAce])
        let xt1 = FilmSimulation.allCases.filter { xt1Set.contains($0) }
        let gen3 = FilmSimulation.allCases.filter { gen3Set.contains($0) }
        let gen4 = FilmSimulation.allCases.filter { gen4Set.contains($0) }
        let gen5 = FilmSimulation.allCases.filter { gen5Set.contains($0) }

        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen2), xt1)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen3), gen3)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen4), gen4)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen5), gen5)
        XCTAssertEqual(SupportRules.supportedFilmSimulations(on: .gen6), gen5)

        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.acros, on: .gen2))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.classicNeg, on: .gen2))
        XCTAssertTrue(SupportRules.isFilmSimulationSupported(.classicChrome, on: .gen2))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.nostalgicNeg, on: .gen4))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.realaAce, on: .gen4))
        XCTAssertFalse(SupportRules.isFilmSimulationSupported(.eternaCinema, on: .gen3))
        XCTAssertTrue(SupportRules.isFilmSimulationSupported(.realaAce, on: .gen5))
    }

    func testXT1AndXT2AreSupportedInExpectedGenerations() {
        XCTAssertEqual(CameraModel.xt1.generation, .gen2)
        XCTAssertEqual(CameraModel.xt2.generation, .gen3)
        XCTAssertEqual(CameraGeneration.gen2.models.map(\.displayName), ["X-T1"])
        XCTAssertTrue(CameraGeneration.gen3.models.contains(.xt2))
        XCTAssertEqual(CameraModel(productName: "X-T1"), .xt1)
        XCTAssertEqual(CameraModel(productName: "FUJIFILM X-T2"), .xt2)

        // X-T1 keeps core tone/colour/WB controls but not newer features.
        XCTAssertTrue(SupportRules.isSupported(.wbShift, on: .gen2))
        XCTAssertTrue(SupportRules.isSupported(.dynamicRange, on: .gen2))
        XCTAssertTrue(SupportRules.isSupported(.highlight, on: .gen2))
        XCTAssertTrue(SupportRules.isSupported(.sharpness, on: .gen2))
        XCTAssertFalse(SupportRules.isSupported(.dRangePriority, on: .gen2))
        XCTAssertFalse(SupportRules.isSupported(.colorChromeEffect, on: .gen2))
        XCTAssertFalse(SupportRules.isSupported(.grainRoughness, on: .gen2))
        XCTAssertFalse(SupportRules.isSupported(.monochromaticWC, on: .gen2))
        XCTAssertFalse(SupportRules.isSupported(.clarity, on: .gen2))

        // X-T2 shares the existing X-T3-era feature set.
        XCTAssertTrue(SupportRules.isSupported(.dRangePriority, on: .gen3))
        XCTAssertTrue(SupportRules.isSupported(.colorChromeEffect, on: .gen3))
        XCTAssertTrue(SupportRules.isSupported(.grainRoughness, on: .gen3))
        XCTAssertTrue(SupportRules.isSupported(.monochromaticWC, on: .gen3))
        XCTAssertFalse(SupportRules.isSupported(.clarity, on: .gen3))
        XCTAssertFalse(SupportRules.isSupported(.smoothSkin, on: .gen3))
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
        XCTAssertTrue(SupportRules.isWhiteBalanceSupported(.colorTemperature, on: .gen2))
    }

    // MARK: Color Temperature (Kelvin)

    func testColorTemperatureCapabilitiesFallbacksMatchVerifiedSDKSpec() {
        XCTAssertEqual(RecipeParameters().whiteBalanceKelvin, 5600)
        XCTAssertTrue(ColorTemperatureCapabilities.documentedValues.contains(5600))
        XCTAssertTrue(ColorTemperatureCapabilities.tenKelvinValues.contains(5600))
        XCTAssertTrue(ColorTemperatureCapabilities.tenKelvinValues.contains(5610))
        XCTAssertEqual(ColorTemperatureCapabilities.tenKelvinValues.first, 2500)
        XCTAssertEqual(ColorTemperatureCapabilities.tenKelvinValues.last, 10000)

        let xt4 = ColorTemperatureCapabilities.fallback(for: .xt4)
        XCTAssertTrue(xt4.isSupported)
        XCTAssertTrue(xt4.supports(5600))
        XCTAssertTrue(xt4.supports(5610), "Newer than X-Pro3 supports 10 K increments")

        let xpro3 = ColorTemperatureCapabilities.fallback(for: .xpro3)
        XCTAssertTrue(xpro3.isSupported)
        XCTAssertTrue(xpro3.supports(5600))
        XCTAssertFalse(xpro3.supports(5610), "X-Pro3 uses the documented discrete values")
        XCTAssertEqual(xpro3.nearest(to: 5610), 5600)

        let connected = ColorTemperatureCapabilities.fromCamera(
            supportsColorTemperatureMode: true,
            temperatures: [5600, 3200, 5600, 99999]
        )
        XCTAssertTrue(connected.isSupported)
        XCTAssertEqual(connected.supportedValues, [3200, 5600])
        XCTAssertTrue(connected.supports(3200))
        XCTAssertFalse(connected.supports(4000))
        XCTAssertEqual(connected.nearest(to: 5100), 5600)

        let noMode = ColorTemperatureCapabilities.fromCamera(
            supportsColorTemperatureMode: false,
            temperatures: [3200, 5600]
        )
        XCTAssertFalse(noMode.isSupported)
        XCTAssertFalse(noMode.supports(5600))
        XCTAssertEqual(ColorTemperatureCapabilities.unsupported.supportedValues, [])
    }

    func testColorTemperatureIsIncludedInPlanOnlyForColorTemperatureMode() throws {
        var params = RecipeParameters()
        params.whiteBalance = .colorTemperature
        params.whiteBalanceKelvin = 5600
        let plan = try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)
        let keys = plan.entries.map(\.key)
        let wbIndex = try XCTUnwrap(keys.firstIndex(of: .parameter(.whiteBalance)))
        let kelvinIndex = try XCTUnwrap(keys.firstIndex(of: .parameter(.whiteBalanceKelvin)))
        XCTAssertLessThan(wbIndex, kelvinIndex, "White Balance mode must come before Kelvin in the plan")
        XCTAssertEqual(plan.entries[kelvinIndex].valueText, "5600 K")
        XCTAssertEqual(plan.entries[kelvinIndex].labelKey, "param.whiteBalanceKelvin.label")
        XCTAssertFalse(plan.skipped.contains { $0.key == .whiteBalanceKelvin })
        XCTAssertEqual(ParameterValue.whiteBalanceKelvin(5600).displayText, "5600 K")

        // Switching to another WB mode hides/omits Kelvin from the transfer
        // without discarding or reporting it as skipped.
        params.whiteBalance = .shade
        let daylight = try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)
        XCTAssertFalse(daylight.entries.contains { $0.key == .parameter(.whiteBalanceKelvin) })
        XCTAssertFalse(daylight.skipped.contains { $0.key == .whiteBalanceKelvin })
        XCTAssertEqual(daylight.sanitizedParameters.whiteBalanceKelvin, 5600)
    }

    func testInvalidKelvinValueIsRejectedByPlanAndModel() {
        var params = RecipeParameters()
        params.whiteBalance = .colorTemperature
        params.whiteBalanceKelvin = 1200
        XCTAssertThrowsError(try RecipeWriter.plan(parameters: params, filmSimulation: .classicChrome, generation: .gen4)) { error in
            guard case CameraTransportError.writeFailed = error else {
                return XCTFail("Expected writeFailed, got \(error)")
            }
        }

        // The parameter setter clamps to the documented SDK range.
        var clamped = RecipeParameters()
        clamped.set(.whiteBalanceKelvin(12000), for: .whiteBalanceKelvin)
        XCTAssertEqual(clamped.whiteBalanceKelvin, 10000)
        clamped.set(.whiteBalanceKelvin(1000), for: .whiteBalanceKelvin)
        XCTAssertEqual(clamped.whiteBalanceKelvin, 2500)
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
        // New recipes start from a neutral baseline: 0, Auto, Off and
        // PROVIA / Standard.
        let p = RecipeParameters()
        XCTAssertEqual(p.whiteBalance, .auto)
        XCTAssertEqual(p.whiteBalanceKelvin, 5600)
        XCTAssertEqual(p.wbShiftR, 0)
        XCTAssertEqual(p.wbShiftB, 0)
        XCTAssertEqual(p.dynamicRange, .auto)
        XCTAssertEqual(p.dRangePriority, .off)
        XCTAssertEqual(p.areaOptimalDRange, .off)
        XCTAssertEqual(p.highlight, 0)
        XCTAssertEqual(p.shadow, 0)
        XCTAssertEqual(p.color, 0)
        XCTAssertEqual(p.sharpness, 0)
        XCTAssertEqual(p.clarity, 0)
        XCTAssertEqual(p.highISONR, 0)
        XCTAssertEqual(p.monochromaticWC, 0)
        XCTAssertEqual(p.monochromaticMG, 0)
        XCTAssertEqual(p.colorChromeEffect, .off)
        XCTAssertEqual(p.colorChromeFXBlue, .off)
        XCTAssertEqual(p.grainRoughness, .off)
        XCTAssertEqual(p.grainSize, .small)
        XCTAssertEqual(p.smoothSkin, .off)
        XCTAssertEqual(SupportRules.defaultValue(for: .filmSimulation), .filmSimulation(.provia))
        XCTAssertEqual(SupportRules.defaultValue(for: .whiteBalance), .whiteBalance(.auto))
        XCTAssertEqual(SupportRules.defaultValue(for: .dynamicRange), .dynamicRange(.auto))
        XCTAssertEqual(SupportRules.defaultValue(for: .areaOptimalDRange), .areaOptimalDRange(.off))
        XCTAssertEqual(SupportRules.defaultValue(for: .highlight), .highlight(0))
        XCTAssertEqual(SupportRules.defaultValue(for: .wbShift), .wbShift(r: 0, b: 0))
        XCTAssertEqual(SupportRules.defaultValue(for: .colorChromeEffect), .colorChromeEffect(.off))
        XCTAssertEqual(SupportRules.defaultValue(for: .grainRoughness), .grainRoughness(.off))
        XCTAssertEqual(Recipe(name: "Fresh").filmSimulation, .provia)
        XCTAssertEqual(Recipe(name: "Fresh").parameters, RecipeParameters())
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
        XCTAssertEqual(plan.sanitizedParameters.clarity, 0)
        XCTAssertEqual(plan.sanitizedParameters.colorChromeFXBlue, .off)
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
        XCTAssertEqual(readouts["wbShiftR"], "0")
        XCTAssertEqual(readouts["wbShiftB"], "0")
        XCTAssertEqual(readouts["highlight"], "0")
        XCTAssertEqual(readouts["color"], "0")
        XCTAssertEqual(readouts["filmSimulation"], "Classic Chrome")
    }

    func testWritingUnsupportedFilmSkipsItAndFallsBack() throws {
        let plan = try RecipeWriter.plan(parameters: RecipeParameters(), filmSimulation: .nostalgicNeg, generation: .gen4)
        XCTAssertFalse(plan.isFilmSimulationSupported)
        XCTAssertEqual(plan.writtenFilmSimulation, .provia)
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
        XCTAssertEqual(plan.sanitizedParameters.whiteBalance, .auto)
        let wbEntry = plan.entries.first { $0.key == .parameter(.whiteBalance) }
        XCTAssertEqual(wbEntry?.valueText, "Auto")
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

    // MARK: Recipe setting slider ranges

    func testRecipeSettingSliderRangesMatchSpec() {
        let expected: [ParameterKey: ClosedRange<Double>] = [
            .highlight: -2...4,
            .shadow: -2...4,
            .color: -4...4,
            .sharpness: -4...4,
            .clarity: -5...5,
            .highISONR: -4...4,
            .monochromaticWC: -9...9,
            .monochromaticMG: -9...9
        ]
        for key in ParameterKey.sliderKeys {
            let spec = ParameterSpec.spec(for: key)
            XCTAssertTrue(spec.isSlider, "\(key) should be a slider")
            XCTAssertEqual(spec.sliderRange, expected[key], "Unexpected slider range for \(key)")
        }
        XCTAssertEqual(ParameterSpec.spec(for: .highlight).step, 0.5)
        XCTAssertEqual(ParameterSpec.spec(for: .shadow).step, 0.5)
    }

    func testRecipeSettingSlidersCoverTheirFullRange() {
        // Integer-valued sliders (color, sharpness, clarity, high ISO NR, mono)
        // previously fell back to a 0...1 slider range; every slider must now
        // span its full spec range from minimum to maximum.
        for key in [ParameterKey.highlight, .shadow, .color, .sharpness, .clarity, .highISONR, .monochromaticWC, .monochromaticMG] {
            let range = ParameterSpec.spec(for: key).sliderRange
            let lower = ParameterValue.sliderValue(range.lowerBound, for: key)
            let upper = ParameterValue.sliderValue(range.upperBound, for: key)

            var params = RecipeParameters()
            params.set(lower, for: key)
            XCTAssertEqual(params.value(for: key), lower, "Lower slider bound is outside the allowed range for \(key)")
            params.set(upper, for: key)
            XCTAssertEqual(params.value(for: key), upper, "Upper slider bound is outside the allowed range for \(key)")

            // Values beyond the slider bounds are clamped by the model.
            params.set(ParameterValue.sliderValue(range.lowerBound - 5, for: key), for: key)
            XCTAssertEqual(params.value(for: key), lower, "\(key) should clamp below its minimum")
            params.set(ParameterValue.sliderValue(range.upperBound + 5, for: key), for: key)
            XCTAssertEqual(params.value(for: key), upper, "\(key) should clamp above its maximum")
        }
    }
}
