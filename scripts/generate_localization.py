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
    "connection.connectedFormat": ("%@ Connected", "%@ đã kết nối"),
    "connection.connecting": ("Connecting…", "Đang kết nối…"),
    "connection.failed": ("Connection failed", "Kết nối thất bại"),
    "connection.notConnected": ("Not connected", "Chưa kết nối"),
    "connection.sdkLoadFailed": ("Could not load the Fujifilm SDK.", "Không thể tải Fujifilm SDK."),
    "connection.sdkNotInitialized": ("The Fujifilm SDK is not ready.", "Fujifilm SDK chưa sẵn sàng."),
    "connection.unsupportedCamera": (
        "Unsupported camera model: %@.",
        "Dòng máy ảnh chưa được hỗ trợ: %@.",
    ),

    # Toolbar / editor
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
    "toolbar.importHelp": ("Import a recipe from a JSON file", "Nhập công thức từ tệp JSON"),
    "toolbar.recipeName": ("Recipe name", "Tên công thức"),
    "toolbar.reset": ("Reset", "Đặt lại"),
    "toolbar.resetHelp": ("Restore the values from the last save", "Khôi phục giá trị từ lần lưu gần nhất"),
    "toolbar.saveHelp": ("Save recipe (⌘S)", "Lưu công thức (⌘S)"),
    "toolbar.saveRecipe": ("Save recipe", "Lưu công thức"),
    "toolbar.sendHelp": ("Open Camera Transfer", "Mở Chuyển sang máy ảnh"),
    "toolbar.sendToCamera": ("Send to camera", "Gửi tới máy ảnh"),
    "toolbar.unsaved": ("Unsaved changes", "Thay đổi chưa lưu"),

    # Screen titles
    "screen.editor.title": ("Recipe Editor", "Trình chỉnh công thức"),
    "screen.recipes.title": ("My Recipes", "Công thức của tôi"),
    "screen.transfer.title": ("Camera Transfer", "Chuyển sang máy ảnh"),
    "screen.library.title": ("Recipe Library", "Thư viện công thức"),
    "screen.profiles.title": ("Camera Profiles", "Hồ sơ máy ảnh"),
    "screen.settings.title": ("Settings", "Cài đặt"),

    # Sidebar
    "sidebar.workspace": ("WORKSPACE", "KHÔNG GIAN LÀM VIỆC"),
    "sidebar.preferences": ("PREFERENCES", "TÙY CHỌN"),
    "sidebar.subtitle": ("STUDIO · FUJIFILM SDK", "STUDIO · FUJIFILM SDK"),
    "sidebar.note": (
        "FUJI RECIPE STUDIO · FUJIFILM CAMERA SDK · CONNECT VIA USB",
        "FUJI RECIPE STUDIO · FUJIFILM CAMERA SDK · KẾT NỐI QUA USB",
    ),

    # Parameter labels
    "param.filmSimulation.label": ("Film Simulation", "Mô phỏng phim"),
    "param.whiteBalance.label": ("White Balance", "Cân bằng trắng"),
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

    # My Recipes
    "recipes.action.delete": ("Delete", "Xóa"),
    "recipes.action.duplicate": ("Duplicate", "Nhân bản"),
    "recipes.action.open": ("Open", "Mở"),
    "recipes.allFilmSimulations": ("All film simulations", "Tất cả mô phỏng phim"),
    "recipes.col.camera": ("CAMERA", "MÁY ẢNH"),
    "recipes.col.film": ("FILM SIMULATION", "MÔ PHỎNG PHIM"),
    "recipes.col.name": ("NAME", "TÊN"),
    "recipes.col.updated": ("UPDATED", "CẬP NHẬT"),
    "recipes.count.one": ("1 recipe", "1 công thức"),
    "recipes.count.other": ("%ld recipes", "%ld công thức"),
    "recipes.empty": ("No recipes match.", "Không có công thức nào phù hợp."),
    "recipes.filterLabel": ("Filter by film simulation", "Lọc theo mô phỏng phim"),
    "recipes.hint": ("All your recipes", "Tất cả công thức của bạn"),
    "recipes.new": ("New recipe", "Công thức mới"),
    "recipes.searchPlaceholder": ("Search recipes", "Tìm công thức"),
    "recipes.title": ("My Recipes", "Công thức của tôi"),

    # Camera Transfer
    "transfer.allSupported": (
        "All settings are supported by this camera model.",
        "Tất cả thiết lập đều được dòng máy ảnh này hỗ trợ.",
    ),
    "transfer.cameraSkippedFormat": (
        "Skipped by camera: %@.",
        "Máy ảnh bỏ qua: %@.",
    ),
    "transfer.detailHint": (
        "From Recipe Editor · only settings supported by the selected model",
        "Từ Trình chỉnh công thức · chỉ các thiết lập được dòng máy đã chọn hỗ trợ",
    ),
    "transfer.detailTitle": ("Recipe to write to camera", "Công thức sẽ ghi vào máy ảnh"),
    "transfer.invalidPlan": (
        "This recipe contains values that cannot be written.",
        "Công thức này chứa giá trị không thể ghi.",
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
    "library.add": ("Add to My Recipes", "Thêm vào Công thức của tôi"),
    "library.added": ("Added", "Đã thêm"),
    "library.count.one": ("1 sample recipe", "1 công thức mẫu"),
    "library.count.other": ("%ld sample recipes", "%ld công thức mẫu"),
    "library.hint": (
        "Sample recipes you can add to your collection",
        "Các công thức mẫu bạn có thể thêm vào bộ sưu tập",
    ),
    "library.sampleRecipe": ("Sample recipe", "Công thức mẫu"),
    "library.searchPlaceholder": ("Search the library", "Tìm trong thư viện"),
    "library.title": ("Recipe Library", "Thư viện công thức"),

    # Camera Profiles
    "profiles.defaultBadge": ("Default", "Mặc định"),
    "profiles.defaultProfileButton": ("Default profile", "Hồ sơ mặc định"),
    "profiles.delete": ("Delete profile", "Xóa hồ sơ"),
    "profiles.empty": ("No camera profiles.", "Không có hồ sơ máy ảnh."),
    "profiles.field.firmware": ("Firmware version", "Phiên bản phần mềm máy"),
    "profiles.field.model": ("Camera model", "Dòng máy ảnh"),
    "profiles.field.name": ("Profile name", "Tên hồ sơ"),
    "profiles.field.namePlaceholder": ("Profile name", "Tên hồ sơ"),
    "profiles.firmwarePlaceholder": (
        "Enter the version shown on the camera",
        "Nhập phiên bản hiển thị trên máy ảnh",
    ),
    "profiles.hint": (
        "Each profile is tied to a camera model and shows which settings it supports",
        "Mỗi hồ sơ gắn với một dòng máy ảnh và cho biết các thiết lập được hỗ trợ",
    ),
    "profiles.nameError": ("Profile name cannot be empty.", "Tên hồ sơ không được để trống."),
    "profiles.new": ("New profile", "Hồ sơ mới"),
    "profiles.newName": ("New profile", "Hồ sơ mới"),
    "profiles.notSupported": ("Not supported", "Không hỗ trợ"),
    "profiles.setDefault": ("Set as default", "Đặt làm mặc định"),
    "profiles.supported": ("Supported", "Được hỗ trợ"),
    "profiles.title": ("Camera Profiles", "Hồ sơ máy ảnh"),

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
        "“%@” will be removed from My Recipes. This cannot be undone.",
        "“%@” sẽ bị xóa khỏi Công thức của tôi. Không thể hoàn tác.",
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
    "error.notConnected": ("Camera is not connected.", "Máy ảnh chưa được kết nối."),
    "error.slotOutOfRange": ("Slot C%ld is out of range.", "Khe C%ld nằm ngoài phạm vi."),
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
    "menu.myRecipes": ("My Recipes", "Công thức của tôi"),
    "menu.cameraTransfer": ("Camera Transfer", "Chuyển sang máy ảnh"),
    "menu.recipeLibrary": ("Recipe Library", "Thư viện công thức"),
    "menu.cameraProfiles": ("Camera Profiles", "Hồ sơ máy ảnh"),
    "menu.settings": ("Settings", "Cài đặt"),
    "menu.camera": ("Camera", "Máy ảnh"),
    "menu.sendToCamera": ("Send to Camera", "Gửi tới máy ảnh"),
    "menu.writeSelectedSlot": ("Write to Selected Slot", "Ghi vào khe đã chọn"),
    "menu.fujifilmDocs": ("Fujifilm Documentation", "Tài liệu Fujifilm"),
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
