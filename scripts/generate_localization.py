#!/usr/bin/env python3
"""Builds FujiRecipeStudio/Resources/Localizable.xcstrings with English and
Vietnamese values for every UI string."""
from pathlib import Path
import json

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "FujiRecipeStudio" / "Resources" / "Localizable.xcstrings"

T = {
    # Common
    "common.cancel": ("Cancel", "Hủy"),
    "common.clearSearch": ("Clear search", "Xóa tìm kiếm"),
    "common.delete": ("Delete", "Xóa"),
    "common.notSupported": ("Not supported", "Không hỗ trợ"),
    "common.notSupportedOn": ("Not supported on %@", "Không hỗ trợ trên %@"),
    "common.ok": ("OK", "OK"),
    "common.save": ("Save", "Lưu"),
    "common.selected": ("Selected", "Đang chọn"),

    # Connection
    "connection.action.connect": ("Connect camera", "Kết nối máy ảnh"),
    "connection.action.disconnect": ("Disconnect camera", "Ngắt kết nối máy ảnh"),
    "connection.connectedFormat": ("%@ Connected", "%@ đã kết nối"),
    "connection.connecting": ("Connecting…", "Đang kết nối…"),
    "connection.disconnecting": ("Disconnecting…", "Đang ngắt kết nối…"),
    "connection.failed": ("Connection failed", "Kết nối thất bại"),
    "connection.notConnected": ("Not connected", "Chưa kết nối"),
    "connection.sdkLoadFailed": ("Could not load the Fujifilm SDK.", "Không thể tải Fujifilm SDK."),
    "connection.sdkNotInitialized": ("The Fujifilm SDK is not ready.", "Fujifilm SDK chưa sẵn sàng."),
    "connection.unsupportedCamera": (
        "Unsupported camera model: %@.",
        "Dòng máy ảnh chưa được hỗ trợ: %@.",
    ),

    # Toolbar / editor
    "editor.additionalSettings.dynamicRangeCommentLabel": (
        "Dynamic Range Comment:",
        "Nhận xét Dynamic Range:",
    ),
    "editor.additionalSettings.editHelp": ("Double-click to edit", "Nháy đúp để chỉnh sửa"),
    "editor.additionalSettings.exposureCompensation": (
        "Exposure Compensation",
        "Bù phơi sáng",
    ),
    "editor.additionalSettings.iso": ("ISO", "ISO"),
    "editor.additionalSettings.linkLabel": ("Link:", "Liên kết:"),
    "editor.additionalSettings.openLink": ("Open Link", "Mở liên kết"),
    "editor.additionalSettings.manual": (
        "Set manually on the camera (dial or menu)",
        "Đặt thủ công trên máy ảnh (vòng xoay hoặc menu)",
    ),
    "editor.additionalSettings.notSet": ("Not specified", "Chưa xác định"),
    "editor.additionalSettings.title": ("Additional settings", "Thiết lập bổ sung"),
    "editor.cameraModel.label": ("Camera model", "Dòng máy ảnh"),
    "editor.isoNote": (
        "DR200 and DR400 need an ISO at least one or two stops above the camera's base ISO. ISO is not set in this version.",
        "DR200 và DR400 cần ISO cao hơn ISO gốc của máy ảnh ít nhất một hoặc hai stop. Phiên bản này không cài đặt ISO.",
    ),
    "editor.more.duplicate": ("Duplicate recipe", "Nhân bản công thức"),
    "editor.more.label": ("More actions", "Thao tác khác"),
    "editor.more.reset": ("Reset recipe", "Đặt lại công thức"),
    "editor.preview.accessibilityLabel": ("Live recipe preview", "Xem trước công thức trực tiếp"),
    "editor.preview.changePhoto": ("Change photo", "Đổi ảnh"),
    "editor.preview.hint": (
        "Preview is illustrative · rendering may differ from camera JPEG",
        "Hình xem trước chỉ mang tính minh họa · kết quả có thể khác JPEG từ máy ảnh",
    ),
    "editor.preview.referenceHint": (
        "Reference image · shows the final result for this recipe",
        "Ảnh tham chiếu · hiển thị kết quả cuối cùng cho công thức này",
    ),
    "editor.preview.title": ("Image preview", "Xem trước hình ảnh"),
    "editor.settings.hint": (
        "Select a camera model to show supported settings",
        "Chọn một dòng máy ảnh để xem các thiết lập được hỗ trợ",
    ),
    "editor.settings.title": ("Recipe settings", "Thiết lập công thức"),
    "editor.wb.hint": ("Adjust warm/cool color", "Điều chỉnh tông màu ấm/lạnh"),
    "toolbar.import": ("Import", "Nhập"),
    "toolbar.importHelp": (
        "Import a recipe from a .frecipe package or JSON file",
        "Nhập công thức từ gói .frecipe hoặc tệp JSON",
    ),
    "toolbar.recipeName": ("Recipe name", "Tên công thức"),
    "toolbar.renameHelp": ("Double-click to rename", "Nháy đúp để đổi tên"),
    "toolbar.reset": ("Reset", "Đặt lại"),
    "toolbar.resetHelp": ("Restore the values from the last save", "Khôi phục giá trị từ lần lưu gần nhất"),
    "toolbar.saveHelp": ("Save recipe (⌘S)", "Lưu công thức (⌘S)"),
    "toolbar.saveRecipe": ("Save recipe", "Lưu công thức"),
    "toolbar.sendHelp": ("Open Camera Transfer", "Mở Chuyển sang máy ảnh"),
    "toolbar.sendToCamera": ("Send to camera", "Gửi tới máy ảnh"),
    "toolbar.unsaved": ("Unsaved changes", "Thay đổi chưa lưu"),

    # Screen titles
    "screen.editor.title": ("Recipe Editor", "Trình chỉnh công thức"),
    "screen.transfer.title": ("Camera Transfer", "Chuyển sang máy ảnh"),
    "screen.library.title": ("Recipe Library", "Thư viện công thức"),
    "screen.profiles.title": ("Camera Profile", "Hồ sơ máy ảnh"),
    "screen.settings.title": ("Settings", "Cài đặt"),

    # Quit confirmation
    "quit.confirm": ("Exit", "Thoát"),
    "quit.message": (
        "Are you sure you want to exit the app?",
        "Bạn có chắc muốn thoát ứng dụng?",
    ),
    "quit.title": ("Exit Fuji Recipe Studio?", "Thoát Fuji Recipe Studio?"),
    "quit.unsavedMessage": (
        "“%@” has been updated but not saved. If you exit now, those changes will be lost.",
        "“%@” đã được cập nhật nhưng chưa lưu. Nếu thoát bây giờ, các thay đổi sẽ bị mất.",
    ),

    # Sidebar
    "sidebar.workspace": ("WORKSPACE", "KHÔNG GIAN LÀM VIỆC"),
    "sidebar.preferences": ("PREFERENCES", "TÙY CHỌN"),
    "sidebar.subtitle": ("STUDIO", "STUDIO"),
    "sidebar.note": (
        "FUJI RECIPE STUDIO · CONNECT VIA USB",
        "FUJI RECIPE STUDIO · KẾT NỐI QUA USB",
    ),

    # Parameter labels
    "param.filmSimulation.label": ("Film Simulation", "Mô phỏng phim"),
    "param.whiteBalance.label": ("White Balance", "Cân bằng trắng"),
    "param.whiteBalanceKelvin.label": ("Color Temperature", "Nhiệt độ màu"),
    "param.wbShift.label": ("WB Shift (R / B)", "Dịch WB (R / B)"),
    "param.wbShiftR.label": ("WB Shift R", "Dịch WB R"),
    "param.wbShiftB.label": ("WB Shift B", "Dịch WB B"),
    "param.dynamicRange.label": ("Dynamic Range", "Dải tương phản động"),
    "param.dRangePriority.label": ("D-Range Priority", "Ưu tiên dải động"),
    "param.areaOptimalDRange.label": ("Area Optimal D Range", "Dải động tối ưu vùng"),
    "param.highlight.label": ("Highlight", "Vùng sáng"),
    "param.shadow.label": ("Shadow", "Vùng tối"),
    "param.color.label": ("Color", "Màu sắc"),
    "param.sharpness.label": ("Sharpness", "Độ nét"),
    "param.clarity.label": ("Clarity", "Độ rõ"),
    "param.highISONR.label": ("High ISO NR", "Giảm nhiễu ISO cao"),
    "param.monochromaticWC.label": ("WC (Warm–Cool)", "WC (Ấm–Lạnh)"),
    "param.monochromaticMG.label": ("MG (Green–Magenta)", "MG (Lục–Hồng đỏ)"),
    "param.colorChromeEffect.label": ("Color Chrome Effect", "Hiệu ứng Color Chrome"),
    "param.colorChromeFXBlue.label": ("Color Chrome FX Blue", "Color Chrome FX Blue"),
    "param.grainRoughness.label": ("Grain Effect", "Hiệu ứng hạt phim"),
    "param.grainSize.label": ("Grain Size", "Kích thước hạt"),
    "param.smoothSkin.label": ("Smooth Skin Effect", "Hiệu ứng làm mịn da"),

    # Tooltips
    "tooltip.filmSimulation": (
        "Choose the film simulation look. Only simulations supported by the selected camera generation are listed.",
        "Chọn phong cách mô phỏng phim. Chỉ những mô phỏng được dòng máy đã chọn hỗ trợ mới xuất hiện.",
    ),
    "tooltip.whiteBalance": (
        "Sets the base white balance before the R / B shift is applied.",
        "Đặt cân bằng trắng cơ bản trước khi áp dụng dịch R / B.",
    ),
    "tooltip.whiteBalanceKelvin": (
        "Manual white balance color temperature in Kelvin. Shown only when White Balance is Color Temperature; the value is kept when another mode is selected.",
        "Nhiệt độ màu cân bằng trắng thủ công tính bằng Kelvin. Chỉ hiển thị khi Cân bằng trắng là Nhiệt độ màu; giá trị được giữ lại khi chọn chế độ khác.",
    ),
    "tooltip.wbShift": (
        "Fine-tunes white balance. Increase R for warmer, pinker tones; increase B for cooler, bluer tones. Click any point in the pad, or use the arrow keys.",
        "Tinh chỉnh cân bằng trắng. Tăng R để ấm và hồng hơn; tăng B để lạnh và xanh hơn. Nhấp vào bất kỳ điểm nào trong vùng, hoặc dùng phím mũi tên.",
    ),
    "tooltip.dynamicRange": (
        "Controls how much highlight detail is preserved. DR200 and DR400 need a higher ISO than the camera's base ISO.",
        "Kiểm soát lượng chi tiết vùng sáng được giữ lại. DR200 và DR400 cần ISO cao hơn ISO gốc của máy ảnh.",
    ),
    "tooltip.dRangePriority": (
        "Automatically balances highlights and shadows in high-contrast scenes. Available on generations 1 to 3.",
        "Tự động cân bằng vùng sáng và vùng tối trong cảnh tương phản cao. Có trên các thế hệ 1 đến 3.",
    ),
    "tooltip.areaOptimalDRange": (
        "Adjusts dynamic range locally around the focus area. Available on generation 4 cameras.",
        "Điều chỉnh dải động cục bộ quanh vùng lấy nét. Có trên máy ảnh thế hệ 4.",
    ),
    "tooltip.highlightShadow.legacy": (
        "Highlight: lower it to reduce burned-out sky and skin. Shadow: raise or lower shadow depth. Called H Tone / S Tone on this model. Step 1/2 stop.",
        "Vùng sáng: hạ xuống để giảm cháy bầu trời và da. Vùng tối: tăng hoặc giảm độ sâu vùng tối. Trên dòng máy này được gọi là H Tone / S Tone. Bước 1/2 stop.",
    ),
    "tooltip.highlightShadow.modern": (
        "Highlight: lower it to reduce burned-out sky and skin. Shadow: raise or lower shadow depth. Called Tone Curve (H / S) on this model. Step 1/2 stop.",
        "Vùng sáng: hạ xuống để giảm cháy bầu trời và da. Vùng tối: tăng hoặc giảm độ sâu vùng tối. Trên dòng máy này được gọi là Tone Curve (H / S). Bước 1/2 stop.",
    ),
    "tooltip.color": (
        "Adjusts color saturation. Higher values make colors stronger.",
        "Điều chỉnh độ bão hòa màu. Giá trị cao hơn làm màu đậm hơn.",
    ),
    "tooltip.sharpness": (
        "Sharpens or softens fine detail and edges.",
        "Làm sắc nét hoặc mềm hóa chi tiết nhỏ và đường viền.",
    ),
    "tooltip.clarity": (
        "Adds or removes mid-tone contrast, affecting texture and depth.",
        "Tăng hoặc giảm tương phản vùng trung gian, ảnh hưởng đến kết cấu và chiều sâu.",
    ),
    "tooltip.highISONR": (
        "Controls noise reduction at high ISO values. Lower values keep more texture.",
        "Kiểm soát giảm nhiễu ở ISO cao. Giá trị thấp hơn giữ được nhiều kết cấu hơn.",
    ),
    "tooltip.monochromaticWC": (
        "Shifts monochrome tones between warm and cool. Used only with ACROS or MONOCHROME.",
        "Dịch tông đơn sắc giữa ấm và lạnh. Chỉ dùng với ACROS hoặc MONOCHROME.",
    ),
    "tooltip.monochromaticMG": (
        "Shifts monochrome tones between green and magenta. Used only with ACROS or MONOCHROME.",
        "Dịch tông đơn sắc giữa lục và hồng đỏ. Chỉ dùng với ACROS hoặc MONOCHROME.",
    ),
    "tooltip.colorChromeEffect": (
        "Deepens saturated colors such as red, yellow and green.",
        "Làm sâu các màu bão hòa như đỏ, vàng và lục.",
    ),
    "tooltip.colorChromeFXBlue": (
        "Deepens blue and cyan tones, especially in the sky.",
        "Làm sâu các tông xanh dương và xanh lơ, đặc biệt ở bầu trời.",
    ),
    "tooltip.grainRoughness": (
        "Adds film-like grain. Strong gives the most pronounced texture.",
        "Thêm hạt giống phim. Strong cho kết cấu rõ nhất.",
    ),
    "tooltip.grainSize": (
        "Selects the size of the grain when Grain Effect is on.",
        "Chọn kích thước hạt khi Hiệu ứng hạt phim đang bật.",
    ),
    "tooltip.smoothSkin": (
        "Softens skin tone and texture for portraits.",
        "Làm mềm tông da và kết cấu da cho ảnh chân dung.",
    ),
    "tooltip.additionalISO": (
        "The ISO setting for this recipe. Set it manually on the camera with its dial or menu; the app does not write ISO. Double-click the value to edit.",
        "Thiết lập ISO cho công thức này. Đặt thủ công trên máy ảnh bằng vòng xoay hoặc menu; ứng dụng không ghi ISO. Nháy đúp vào giá trị để chỉnh sửa.",
    ),
    "tooltip.additionalExposureCompensation": (
        "The exposure compensation for this recipe. Set it manually on the camera with its dial or menu; the app does not write it. Double-click the value to edit.",
        "Bù phơi sáng cho công thức này. Đặt thủ công trên máy ảnh bằng vòng xoay hoặc menu; ứng dụng không ghi giá trị này. Nháy đúp vào giá trị để chỉnh sửa.",
    ),

    # WB notes
    "wb.note.vertical": ("Blue ↔ Yellow on the vertical axis", "Xanh dương ↔ Vàng trên trục dọc"),
    "wb.note.horizontal": ("Cyan ↔ Red on the horizontal axis", "Xanh lơ ↔ Đỏ trên trục ngang"),
    "wb.note.drag": (
        "Click any point in the pad, or use the arrow keys.",
        "Nhấp vào bất kỳ điểm nào trong vùng, hoặc dùng phím mũi tên.",
    ),
    "wb.note.shift": (
        "Increase R: warmer, pinker · Increase B: cooler, bluer",
        "Tăng R: ấm hơn, hồng hơn · Tăng B: lạnh hơn, xanh hơn",
    ),

    # Preview
    "preview.tag": ("LIVE RECIPE PREVIEW", "XEM TRƯỚC CÔNG THỨC TRỰC TIẾP"),
    "preview.sampleCaption": ("Sample image %02ld / %02ld", "Ảnh mẫu %02ld / %02ld"),
    "preview.thumbnailLabel": ("Sample image %ld", "Ảnh mẫu %ld"),
    "preview.modeLabel": ("Preview mode", "Chế độ xem trước"),
    "preview.mode.live": ("Live", "Trực tiếp"),
    "preview.mode.reference": ("Reference", "Tham chiếu"),
    "preview.liveCustomCaption": (
        "Live preview from custom photo",
        "Xem trước trực tiếp từ ảnh tùy chỉnh",
    ),
    "preview.referenceTag": ("REFERENCE PHOTO", "ẢNH THAM CHIẾU"),
    "preview.referenceCaption": ("Reference image for this recipe", "Ảnh tham chiếu cho công thức này"),
    "preview.referenceAccessibilityLabel": ("Reference image", "Ảnh tham chiếu"),
    "preview.useSample": ("Use sample", "Dùng ảnh mẫu"),
    "preview.referenceErrorTitle": ("Could not use image", "Không thể dùng ảnh"),
    "preview.referencePickerPrompt": ("Use image", "Dùng ảnh"),
    "preview.referencePickerTitle": ("Choose a reference image", "Chọn ảnh tham chiếu"),
    "preview.referenceSetFailed": (
        "The selected file could not be used as a reference image.",
        "Không thể dùng tệp đã chọn làm ảnh tham chiếu.",
    ),

    # Undo
    "undo.action.parameter": ("Change %@", "Thay đổi %@"),
    "undo.action.rename": ("Rename recipe", "Đổi tên công thức"),

    # Recipe data
    "recipe.untitled": ("Untitled", "Chưa đặt tên"),
    "recipe.copySuffix": (" (copy)", " (bản sao)"),
    "recipe.importedSuffix": (" (imported)", " (đã nhập)"),

    # Recipes (Recipe Library cards and shared recipe actions)
    "recipes.action.delete": ("Delete", "Xóa"),
    "recipes.action.duplicate": ("Duplicate", "Nhân bản"),
    "recipes.action.open": ("Open", "Mở"),
    "recipes.allFilmSimulations": ("All film simulations", "Tất cả mô phỏng phim"),
    "recipes.count.one": ("1 recipe", "1 công thức"),
    "recipes.count.other": ("%ld recipes", "%ld công thức"),
    "recipes.empty": ("No recipes match.", "Không có công thức nào phù hợp."),
    "recipes.filterLabel": ("Filter by film simulation", "Lọc theo mô phỏng phim"),
    "recipes.new": ("New recipe", "Công thức mới"),

    # Camera Transfer
    "transfer.allSupported": (
        "All settings are supported by this camera model.",
        "Tất cả thiết lập đều được dòng máy ảnh này hỗ trợ.",
    ),
    "transfer.backupButton": ("Back up recipes", "Sao lưu công thức"),
    "transfer.backupFolderMessage": (
        "Choose a folder to save all non-empty C1–C7 recipes as .frecipe packages.",
        "Chọn thư mục để lưu tất cả công thức C1–C7 đang có thành tệp .frecipe.",
    ),
    "transfer.backupFolderPrompt": ("Back Up Here", "Sao lưu vào đây"),
    "transfer.backupFolderTitle": ("Back up camera recipes", "Sao lưu công thức từ máy ảnh"),
    "transfer.backupHelp": (
        "Save every recipe in C1–C7 on the camera as .frecipe files in a selected folder",
        "Lưu mọi công thức trong C1–C7 trên máy ảnh thành tệp .frecipe vào thư mục được chọn",
    ),
    "transfer.backupInProgress": (
        "Reading camera recipes and backing them up…",
        "Đang đọc và sao lưu công thức từ máy ảnh…",
    ),
    "transfer.backupNoRecipes": (
        "No recipes found on the camera to back up.",
        "Không tìm thấy công thức nào trên máy ảnh để sao lưu.",
    ),
    "transfer.backupSuccess": (
        "Backed up %ld camera recipes as .frecipe files.",
        "Đã sao lưu %ld công thức từ máy ảnh thành tệp .frecipe.",
    ),
    "transfer.backingUp": ("Backing up…", "Đang sao lưu…"),
    "transfer.cameraSkippedFormat": (
        "Skipped by camera: %@.",
        "Máy ảnh bỏ qua: %@.",
    ),
    "transfer.cameraSlotName": ("Camera C%ld", "Máy C%ld"),
    "transfer.currentRecipeHeading": (
        "Current recipe of camera: %@",
        "Công thức hiện tại của máy ảnh: %@",
    ),
    "transfer.detailHint": (
        "From Recipe Editor · only settings supported by the selected model",
        "Từ Trình chỉnh công thức · chỉ các thiết lập được dòng máy đã chọn hỗ trợ",
    ),
    "transfer.detailHint.connected": (
        "Current slot recipe and the new recipe to write",
        "Công thức hiện tại trong khe và công thức mới sẽ ghi",
    ),
    "transfer.detailTitle": ("Recipe to write to camera", "Công thức sẽ ghi vào máy ảnh"),
    "transfer.newRecipeHeading": ("New recipe to write: %@", "Công thức mới sẽ ghi: %@"),
    "transfer.invalidPlan": (
        "This recipe contains values that cannot be written.",
        "Công thức này chứa giá trị không thể ghi.",
    ),
    "transfer.kelvinAppliedUnverifiedFormat": (
        "Applied (unverified): Color Temperature %@.",
        "Đã áp dụng (chưa xác minh): Nhiệt độ màu %@.",
    ),
    "transfer.kelvinVerifiedFormat": (
        "Verified: Color Temperature %@.",
        "Đã xác minh: Nhiệt độ màu %@.",
    ),
    "transfer.note.connected": (
        "Connected to %@ · writes use the Fujifilm SDK",
        "Đã kết nối %@ · ghi bằng Fujifilm SDK",
    ),
    "transfer.note.connecting": (
        "Looking for a connected camera…",
        "Đang tìm máy ảnh được kết nối…",
    ),
    "transfer.note.demo": (
        "Demo mode · writes stay in the app",
        "Chế độ demo · dữ liệu chỉ lưu trong ứng dụng",
    ),
    "transfer.note.notConnected": (
        "No camera connected · connect via USB in USB TETHER SHOOTING AUTO mode",
        "Chưa kết nối máy ảnh · kết nối qua USB ở chế độ USB TETHER SHOOTING AUTO",
    ),
    "transfer.overwriteButton": ("Overwrite %@", "Ghi đè %@"),
    "transfer.progress.colorTemperatureFormat": (
        "Writing Color Temperature %@…",
        "Đang ghi Nhiệt độ màu %@…",
    ),
    "transfer.progress.preparing": (
        "Preparing to write…",
        "Đang chuẩn bị ghi…",
    ),
    "transfer.progress.verifyingColorTemperatureFormat": (
        "Verifying Color Temperature %@…",
        "Đang xác minh Nhiệt độ màu %@…",
    ),
    "transfer.progress.whiteBalanceMode": (
        "Setting White Balance mode…",
        "Đang đặt chế độ cân bằng trắng…",
    ),
    "transfer.readButton": ("Read from camera", "Đọc từ máy ảnh"),
    "transfer.readHelp": (
        "Read all C1–C7 recipes stored on the camera",
        "Đọc tất cả công thức C1–C7 đang lưu trên máy ảnh",
    ),
    "transfer.readSuccess": (
        "Read %ld camera slots from the camera.",
        "Đã đọc %ld khe từ máy ảnh.",
    ),
    "transfer.reading": ("Reading…", "Đang đọc…"),
    "transfer.skippedFormat": (
        "Skipped because this camera model does not support them: %@.",
        "Bỏ qua vì dòng máy ảnh này không hỗ trợ: %@.",
    ),
    "transfer.slot.empty": ("Empty", "Trống"),
    "transfer.slot.emptySubtitle": ("No recipe yet", "Chưa có công thức"),
    "transfer.slotsHint": ("C1 – C7 on camera", "C1 – C7 trên máy ảnh"),
    "transfer.slotsTitle": ("Custom slots", "Khe tùy chỉnh"),
    "transfer.usedFormat": ("%ld / 7 used", "Đã dùng %ld / 7"),
    "transfer.writeButton": ("Write to %@", "Ghi vào %@"),
    "transfer.writeTo": ("Write to", "Ghi vào"),
    "transfer.wroteFormat": (
        "Wrote \"%@\" (%ld settings) to C%ld.",
        "Đã ghi \"%@\" (%ld thiết lập) vào C%ld.",
    ),

    # Recipe Library
    "library.favorite.add": ("Add to favorites", "Thêm vào yêu thích"),
    "library.favorite.remove": ("Remove from favorites", "Bỏ khỏi yêu thích"),
    "library.hint": ("All your saved recipes", "Tất cả công thức đã lưu của bạn"),
    "library.nextImage": ("Next photo", "Ảnh tiếp theo"),
    "library.openSource": (
        "Open original recipe in browser",
        "Mở công thức gốc trong trình duyệt",
    ),
    "library.nextPage": ("Next page", "Trang sau"),
    "library.noRecipes": (
        "No recipes yet. Create one to get started.",
        "Chưa có công thức nào. Hãy tạo công thức đầu tiên.",
    ),
    "library.pageIndicator": ("Page %ld of %ld", "Trang %ld / %ld"),
    "library.previousImage": ("Previous photo", "Ảnh trước"),
    "library.previousPage": ("Previous page", "Trang trước"),
    "library.searchPlaceholder": ("Search the library", "Tìm trong thư viện"),
    "library.title": ("Recipe Library", "Thư viện công thức"),

    # Camera Profiles
    "profiles.action.retry": ("Retry", "Thử lại"),
    "profiles.backup.button": ("Back up camera settings", "Sao lưu cài đặt máy ảnh"),
    "profiles.backup.help": (
        "Download all camera settings from the connected camera and save them in this profile.",
        "Tải toàn bộ cài đặt từ máy ảnh đang kết nối và lưu vào hồ sơ này.",
    ),
    "profiles.backup.inProgress": (
        "Backing up camera settings…",
        "Đang sao lưu cài đặt máy ảnh…",
    ),
    "profiles.backup.inProgressButton": ("Backing up…", "Đang sao lưu…"),
    "profiles.backup.invalid": (
        "The camera returned an invalid settings backup.",
        "Máy ảnh trả về bản sao lưu cài đặt không hợp lệ.",
    ),
    "profiles.backup.lastFormat": ("Last backup: %@ · %@", "Sao lưu gần nhất: %@ · %@"),
    "profiles.backup.modelMismatch": (
        "Connect %@ to back up this profile (currently connected: %@).",
        "Hãy kết nối %@ để sao lưu hồ sơ này (hiện đang kết nối: %@).",
    ),
    "profiles.backup.none": (
        "No camera backup saved for this profile yet.",
        "Hồ sơ này chưa có bản sao lưu cài đặt máy ảnh.",
    ),
    "profiles.backup.notConnected": (
        "Connect a camera to back up its settings.",
        "Hãy kết nối máy ảnh để sao lưu cài đặt.",
    ),
    "profiles.backup.saveFailed": (
        "Could not save the camera backup file.",
        "Không thể lưu tệp sao lưu máy ảnh.",
    ),
    "profiles.backup.section": ("Camera backup", "Sao lưu máy ảnh"),
    "profiles.empty.message": (
        "Connect a Fujifilm camera via USB to view its information. It will be loaded automatically.",
        "Kết nối máy ảnh Fujifilm qua USB để xem thông tin. Thông tin sẽ được tải tự động.",
    ),
    "profiles.empty.title": ("No camera connected", "Chưa kết nối máy ảnh"),
    "profiles.error.infoTitle": ("Camera information unavailable", "Không có thông tin máy ảnh"),
    "profiles.error.title": ("Camera connection failed", "Kết nối máy ảnh thất bại"),
    "profiles.field.firmware": ("Firmware version", "Phiên bản phần mềm máy"),
    "profiles.field.model": ("Camera model", "Dòng máy ảnh"),
    "profiles.hint": (
        "Live information reported by the connected camera",
        "Thông tin trực tiếp do máy ảnh đang kết nối cung cấp",
    ),
    "profiles.info.connection": ("Connection", "Kết nối"),
    "profiles.info.name": ("Camera name", "Tên máy ảnh"),
    "profiles.info.serial": ("Serial number", "Số máy"),
    "profiles.info.series": ("Series", "Dòng sản phẩm"),
    "profiles.info.unavailable": ("Unavailable", "Không có"),
    "profiles.info.unavailableMessage": (
        "The connected camera did not return its information. Try again.",
        "Máy ảnh đang kết nối không trả về thông tin. Hãy thử lại.",
    ),
    "profiles.section.device": ("Device information", "Thông tin thiết bị"),
    "profiles.section.settings": ("Supported settings", "Thiết lập được hỗ trợ"),
    "profiles.state.connecting": (
        "Looking for a connected camera…",
        "Đang tìm máy ảnh được kết nối…",
    ),
    "profiles.state.loading": ("Reading camera information…", "Đang đọc thông tin máy ảnh…"),
    "profiles.nameError": ("Profile name cannot be empty.", "Tên hồ sơ không được để trống."),
    "profiles.new": ("New profile", "Hồ sơ mới"),
    "profiles.newName": ("New profile", "Hồ sơ mới"),
    "profiles.notSupported": ("Not supported", "Không hỗ trợ"),
    "profiles.setDefault": ("Set as default", "Đặt làm mặc định"),
    "profiles.supported": ("Supported", "Được hỗ trợ"),
    "profiles.title": ("Camera Profile", "Hồ sơ máy ảnh"),

    # Settings
    "settings.about.connection": ("Camera connection status", "Trạng thái kết nối máy ảnh"),
    "settings.about.title": ("About", "Giới thiệu"),
    "settings.about.version": ("Version", "Phiên bản"),
    "settings.camera.autoProfile": (
        "Select profile automatically when connecting",
        "Tự động chọn hồ sơ khi kết nối",
    ),
    "settings.camera.confirmOverwrite": (
        "Confirm before overwriting a slot",
        "Xác nhận trước khi ghi đè khe",
    ),
    "settings.camera.defaultModel": ("Default camera model", "Dòng máy ảnh mặc định"),
    "settings.camera.defaultModelSubtitle": (
        "Used at launch when no profile is selected",
        "Dùng khi khởi động nếu chưa chọn hồ sơ",
    ),
    "settings.camera.title": ("Camera", "Máy ảnh"),
    "settings.appearance.dark": ("Dark", "Tối"),
    "settings.appearance.light": ("Light", "Sáng"),
    "settings.appearance.system": ("System", "Hệ thống"),
    "settings.general.appearance": ("Appearance", "Giao diện"),
    "settings.general.language": ("Language", "Ngôn ngữ"),
    "settings.general.saveOnLeave": (
        "Save recipe when leaving the editor",
        "Lưu công thức khi rời trình chỉnh sửa",
    ),
    "settings.general.title": ("General", "Chung"),
    "settings.general.tooltips": ("Show tooltips on hover", "Hiện chú thích khi di chuột"),
    "settings.language.english": ("English", "English"),
    "settings.language.system": ("System", "Hệ thống"),
    "settings.language.vietnamese": ("Tiếng Việt", "Tiếng Việt"),
    "settings.preview.accurate": ("Accurate", "Chính xác"),
    "settings.preview.fast": ("Fast", "Nhanh"),
    "settings.preview.quality": ("Preview quality", "Chất lượng xem trước"),
    "settings.preview.qualitySubtitle": ("Accurate is slower", "Chính xác sẽ chậm hơn"),
    "settings.preview.showGrain": ("Show grain in preview", "Hiện hạt phim khi xem trước"),
    "settings.preview.title": ("Preview", "Xem trước"),
    "settings.restartNote": ("Restart to apply", "Khởi động lại để áp dụng"),

    # Sheets
    "sheet.unsaved.title": ("Save changes to %@?", "Lưu thay đổi cho %@?"),
    "sheet.unsaved.message": (
        "Your changes will be lost if you don't save them.",
        "Thay đổi của bạn sẽ bị mất nếu không được lưu.",
    ),
    "sheet.unsaved.discard": ("Discard", "Bỏ thay đổi"),
    "sheet.overwrite.title": ("Overwrite %@?", "Ghi đè %@?"),
    "sheet.overwrite.message": (
        "%@ already contains “%@”. Writing will replace it.",
        "%@ đã chứa “%@”. Ghi vào sẽ thay thế công thức hiện có.",
    ),
    "sheet.overwrite.confirm": ("Overwrite", "Ghi đè"),
    "sheet.deleteRecipe.title": ("Delete recipe?", "Xóa công thức?"),
    "sheet.deleteRecipe.message": (
        "“%@” will be removed from the Recipe Library. This cannot be undone.",
        "“%@” sẽ bị xóa khỏi Thư viện công thức. Không thể hoàn tác.",
    ),
    "sheet.deleteProfile.title": ("Delete profile?", "Xóa hồ sơ?"),
    "sheet.deleteProfile.message": (
        "“%@” will be removed. This cannot be undone.",
        "“%@” sẽ bị xóa. Không thể hoàn tác.",
    ),

    # Errors
    "error.cameraDisconnected": (
        "Lost connection to the camera.",
        "Mất kết nối với máy ảnh.",
    ),
    "error.cameraMovieMode": (
        "Switch the camera to still-image mode and try again.",
        "Hãy chuyển máy ảnh sang chế độ chụp tĩnh rồi thử lại.",
    ),
    "error.cameraSDK": (
        "%@ failed (API 0x%04X, error 0x%08X).",
        "%@ thất bại (API 0x%04X, mã lỗi 0x%08X).",
    ),
    "error.cameraSelectSlot": (
        "Set the camera to C%ld and try again.",
        "Hãy chuyển máy ảnh sang C%ld rồi thử lại.",
    ),
    "error.invalidParameter": ("Invalid value for %@.", "Giá trị không hợp lệ cho %@."),
    "error.kelvinModeVerificationFailed": (
        "Failed: Camera did not keep Color Temperature white balance mode.",
        "Thất bại: Máy ảnh không giữ chế độ cân bằng trắng Nhiệt độ màu.",
    ),
    "error.kelvinOutOfRange": (
        "Failed: Color Temperature %@ is not supported by this camera (%@–%@ available).",
        "Thất bại: Nhiệt độ màu %@ không được máy ảnh này hỗ trợ (khả dụng %@–%@).",
    ),
    "error.kelvinRejected": (
        "Failed: Camera rejected Color Temperature %@.",
        "Thất bại: Máy ảnh từ chối nhiệt độ màu %@.",
    ),
    "error.kelvinVerificationFailed": (
        "Failed: Camera reported Color Temperature %@ instead of %@.",
        "Thất bại: Máy ảnh báo nhiệt độ màu %@ thay vì %@.",
    ),
    "error.notConnected": ("Camera is not connected.", "Máy ảnh chưa được kết nối."),
    "error.slotOutOfRange": ("Slot C%ld is out of range.", "Khe C%ld nằm ngoài phạm vi."),
    "error.slotReadUnsupported": (
        "This camera needs USB RAW CONV./BACKUP RESTORE mode to read C1–C7. Set CONNECTION MODE to USB RAW CONV./BACKUP RESTORE and reconnect. Nothing was written to the camera.",
        "Máy ảnh này cần chế độ USB RAW CONV./BACKUP RESTORE để đọc C1–C7. Hãy đặt CONNECTION MODE thành USB RAW CONV./BACKUP RESTORE rồi kết nối lại. Không có gì bị ghi vào máy ảnh.",
    ),
    "error.unsupportedParameter": (
        "%@ is not supported by this camera model.",
        "Dòng máy ảnh này không hỗ trợ %@.",
    ),

    # Import
    "import.failedTitle": ("Import failed", "Nhập thất bại"),
    "import.invalidFile": (
        "The selected file does not contain a valid recipe.",
        "Tệp đã chọn không chứa công thức hợp lệ.",
    ),

    # Menus
    "menu.newRecipe": ("New Recipe", "Công thức mới"),
    "menu.open": ("Open…", "Mở…"),
    "menu.saveRecipe": ("Save Recipe", "Lưu công thức"),
    "menu.duplicateRecipe": ("Duplicate Recipe", "Nhân bản công thức"),
    "menu.deleteRecipe": ("Delete Recipe", "Xóa công thức"),
    "menu.undo": ("Undo", "Hoàn tác"),
    "menu.redo": ("Redo", "Làm lại"),
    "menu.resetRecipe": ("Reset Recipe", "Đặt lại công thức"),
    "menu.showEditor": ("Show Recipe Editor", "Mở Trình chỉnh công thức"),
    "menu.cameraTransfer": ("Camera Transfer", "Chuyển sang máy ảnh"),
    "menu.recipeLibrary": ("Recipe Library", "Thư viện công thức"),
    "menu.cameraProfiles": ("Camera Profiles", "Hồ sơ máy ảnh"),
    "menu.settings": ("Settings", "Cài đặt"),
    "menu.camera": ("Camera", "Máy ảnh"),
    "menu.sendToCamera": ("Send to Camera", "Gửi tới máy ảnh"),
    "menu.writeSelectedSlot": ("Write to Selected Slot", "Ghi vào khe đã chọn"),
    "menu.fujifilmDocs": ("Fujifilm Documentation", "Tài liệu Fujifilm"),

    # Recipe packages (.frecipe)
    "toolbar.export": ("Export", "Xuất tệp"),
    "toolbar.exportHelp": ("Save a portable .frecipe package", "Lưu gói .frecipe có thể mang đi"),
    "menu.exportPackage": ("Export Recipe Package…", "Xuất gói công thức…"),
    "package.saveFailedTitle": ("Save failed", "Lưu thất bại"),
    "package.notice.title": ("Recipe package saved", "Đã lưu gói công thức"),
    "package.notice.exceedsTarget": (
        "“%@” was saved as a %@ package, which is above the 1 MB target. Image quality was preserved.",
        "“%@” đã được lưu thành gói %@, vượt mục tiêu 1 MB. Chất lượng ảnh được giữ nguyên.",
    ),
    "package.notice.loadedWithWarningsTitle": ("Recipe loaded with warnings", "Đã tải công thức với cảnh báo"),
    "package.error.notAPackage": (
        "The selected file is not a Fuji Recipe Studio recipe package.",
        "Tệp đã chọn không phải là gói công thức của Fuji Recipe Studio.",
    ),
    "package.error.invalidArchive": (
        "The recipe package is damaged or is not a valid .frecipe archive.",
        "Gói công thức bị hỏng hoặc không phải là tệp .frecipe hợp lệ.",
    ),
    "package.error.archiveTooLarge": (
        "The recipe package is too large to open safely.",
        "Gói công thức quá lớn để mở an toàn.",
    ),
    "package.error.tooManyEntries": (
        "The recipe package contains too many files.",
        "Gói công thức chứa quá nhiều tệp.",
    ),
    "package.error.unsafeEntryPath": (
        "The recipe package contains an unsafe file path.",
        "Gói công thức chứa đường dẫn tệp không an toàn.",
    ),
    "package.error.unsupportedCompression": (
        "The recipe package uses an unsupported compression method.",
        "Gói công thức sử dụng phương thức nén không được hỗ trợ.",
    ),
    "package.error.unsupportedSchema": (
        "This recipe package uses an unsupported format version (%ld).",
        "Gói công thức này dùng phiên bản định dạng chưa được hỗ trợ (%ld).",
    ),
    "package.error.invalidManifest": (
        "The recipe package manifest is invalid.",
        "Phần mô tả (manifest) của gói công thức không hợp lệ.",
    ),
    "package.error.invalidRecipe": (
        "The recipe package does not contain a valid recipe.",
        "Gói công thức không chứa công thức hợp lệ.",
    ),
    "package.error.recipeMismatch": (
        "The recipe package manifest does not match the recipe inside it.",
        "Manifest của gói công thức không khớp với công thức bên trong.",
    ),
    "package.error.unsupportedImageFormat": (
        "The selected image format is not supported. Use a JPEG, HEIC, or PNG image.",
        "Định dạng ảnh đã chọn không được hỗ trợ. Hãy dùng ảnh JPEG, HEIC hoặc PNG.",
    ),
    "package.error.unsuitedImage": (
        "The selected file could not be read as an image.",
        "Không thể đọc tệp đã chọn dưới dạng ảnh.",
    ),
    "package.error.imageProcessing": ("The image could not be processed.", "Không thể xử lý ảnh."),
    "package.error.thumbnail": (
        "The recipe thumbnail could not be generated.",
        "Không thể tạo ảnh thu nhỏ cho công thức.",
    ),
    "package.error.photoLimit": (
        "A recipe can include up to %ld sample photos.",
        "Một công thức có thể có tối đa %ld ảnh mẫu.",
    ),
    "package.error.invalidPhotoID": ("The sample photo identifier is invalid.", "Mã ảnh mẫu không hợp lệ."),
    "package.error.photoNotFound": ("The sample photo could not be found.", "Không tìm thấy ảnh mẫu."),
    "package.error.missingAsset": (
        "A recipe file could not be written. Check available disk space and try again.",
        "Không thể ghi tệp công thức. Hãy kiểm tra dung lượng đĩa và thử lại.",
    ),
    "package.error.save": (
        "The recipe package could not be saved. The existing recipe was not changed.",
        "Không thể lưu gói công thức. Công thức hiện có không bị thay đổi.",
    ),
    "package.error.validation": (
        "The generated recipe package failed validation.",
        "Gói công thức vừa tạo không vượt qua kiểm tra.",
    ),
    "package.warning.missingPhoto": (
        "Sample photo %@ is missing from the package and was skipped.",
        "Ảnh mẫu %@ bị thiếu trong gói và đã được bỏ qua.",
    ),
    "package.warning.corruptedPhoto": (
        "Sample photo %@ is damaged and was skipped.",
        "Ảnh mẫu %@ bị hỏng và đã được bỏ qua.",
    ),
    "package.warning.unsupportedPhoto": (
        "Sample photo %@ uses an unsupported format and was skipped.",
        "Ảnh mẫu %@ dùng định dạng không được hỗ trợ và đã được bỏ qua.",
    ),
    "package.warning.missingThumbnail": ("The thumbnail is missing.", "Ảnh thu nhỏ bị thiếu."),
    "package.warning.corruptedThumbnail": ("The thumbnail is damaged.", "Ảnh thu nhỏ bị hỏng."),
    "package.warning.thumbnailRegenerated": (
        "The thumbnail was regenerated from the cover photo.",
        "Ảnh thu nhỏ đã được tạo lại từ ảnh bìa.",
    ),
    "package.warning.thumbnailUnavailable": (
        "No valid cover photo is available; the default placeholder is shown.",
        "Không có ảnh bìa hợp lệ; hiển thị ảnh giữ chỗ mặc định.",
    ),
    "package.warning.exceedsTarget": (
        "The package is larger than the 1 MB target; image quality was preserved.",
        "Gói lớn hơn mục tiêu 1 MB; chất lượng ảnh được giữ nguyên.",
    ),

    # Sample photos
    "editor.samplePhoto.add": ("Add photo", "Thêm ảnh"),
    "editor.samplePhoto.setCover": ("Set as cover", "Đặt làm ảnh bìa"),
    "editor.samplePhoto.caption": ("Photo %ld of %ld", "Ảnh %ld / %ld"),
    "editor.samplePhoto.captionWithCover": ("Photo %ld of %ld · Cover", "Ảnh %ld / %ld · Ảnh bìa"),
    "editor.samplePhoto.selectedLabel": ("Sample photo %ld", "Ảnh mẫu %ld"),
    "editor.samplePhoto.coverLabel": ("Cover photo", "Ảnh bìa"),
    "editor.samplePhoto.coverBadge": ("Cover", "Ảnh bìa"),
    "editor.samplePhoto.maxReached": (
        "A recipe can include up to %ld sample photos.",
        "Một công thức có thể có tối đa %ld ảnh mẫu.",
    ),
    "preview.addPhotoPickerTitle": ("Add sample photo", "Thêm ảnh mẫu"),
    "preview.addPhotoPickerPrompt": ("Add", "Thêm"),
    "preview.replacePhotoPickerTitle": ("Replace sample photo", "Thay ảnh mẫu"),
    "preview.addPhotoFailed": (
        "The selected file could not be used as a photo. Use a JPEG, HEIC, or PNG image.",
        "Không thể dùng tệp đã chọn làm ảnh. Hãy dùng ảnh JPEG, HEIC hoặc PNG.",
    ),
    "recipes.thumbnail.placeholder": ("No recipe thumbnail", "Chưa có ảnh thu nhỏ"),
    "recipes.thumbnail.label": ("Recipe thumbnail", "Ảnh thu nhỏ công thức"),
}

strings = {}
for key, (en, vi) in sorted(T.items()):
    strings[key] = {
        "extractionState": "manual",
        "localizations": {
            "en": {"stringUnit": {"state": "translated", "value": en}},
            "vi": {"stringUnit": {"state": "translated", "value": vi}},
        },
    }

catalog = {
    "sourceLanguage": "en",
    "strings": strings,
    "version": "1.0",
}
OUT.write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(f"Wrote {OUT} with {len(strings)} keys")
