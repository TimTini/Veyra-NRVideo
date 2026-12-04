find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick Multimedia)
# Qt 6.8 adds AGL even when the SDK no longer ships the link stub. Our
# Metal/Quick targets do not call AGL; keep every other Qt link requirement.
if(TARGET WrapOpenGL::WrapOpenGL AND NOT EXISTS "${WrapOpenGL_AGL}/AGL"
        AND NOT EXISTS "${WrapOpenGL_AGL}/AGL.tbd")
    get_target_property(gl_links WrapOpenGL::WrapOpenGL INTERFACE_LINK_LIBRARIES)
    list(REMOVE_ITEM gl_links "-framework AGL" "${WrapOpenGL_AGL}")
    set_property(TARGET WrapOpenGL::WrapOpenGL PROPERTY INTERFACE_LINK_LIBRARIES "${gl_links}")
endif()
find_package(PkgConfig REQUIRED)
pkg_check_modules(AV REQUIRED libavformat libavcodec libavutil)
find_program(FFMPEG_TOOL NAMES ffmpeg REQUIRED)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
qt_standard_project_setup(REQUIRES 6.8)

if(BUILD_TESTING)
    include("${PROJECT_SOURCE_DIR}/cmake/VeyraQuickTests.cmake")
    if(TARGET veyra_qml_quick_tests)
        add_custom_target(veyra_qml_quick_stage
            COMMAND ${CMAKE_COMMAND} -E copy_directory "${PROJECT_SOURCE_DIR}/qml"
                "$<TARGET_FILE_DIR:veyra_qml_quick_tests>/qml"
            COMMAND ${CMAKE_COMMAND} -E copy_directory "${PROJECT_SOURCE_DIR}/tests/qml/quick"
                "$<TARGET_FILE_DIR:veyra_qml_quick_tests>/qml-tests"
            DEPENDS veyra_qml_quick_tests
            VERBATIM)
    endif()
endif()

# A separate executable keeps the export libraries independent of the Qt
# Multimedia plugin's FFmpeg ABI. execv hands cancellation to the encoder.
add_executable(veyra-media MediaWorker.cpp ../../src/engine/ExportStreams.cpp)
target_include_directories(veyra-media PRIVATE ../../include ${AV_INCLUDE_DIRS})
target_link_directories(veyra-media PRIVATE ${AV_STATIC_LIBRARY_DIRS})
target_link_libraries(veyra-media PRIVATE Qt6::Gui ${AV_STATIC_LIBRARIES})
string(JOIN " " av_link_options ${AV_STATIC_LDFLAGS_OTHER})
target_link_options(veyra-media PRIVATE "SHELL:${av_link_options}")

enable_language(OBJCXX)
pkg_check_modules(SWS REQUIRED libswscale)
# Export just the thumbnail interface. Qt Multimedia loads its own FFmpeg.
add_library(veyra-thumbnails SHARED ../../src/ui/ThumbnailProvider.cpp ../../src/engine/PosterFrame.cpp)
target_include_directories(veyra-thumbnails PRIVATE ../../include ${AV_INCLUDE_DIRS} ${SWS_INCLUDE_DIRS})
target_link_directories(veyra-thumbnails PRIVATE ${AV_STATIC_LIBRARY_DIRS} ${SWS_STATIC_LIBRARY_DIRS})
target_link_libraries(veyra-thumbnails PRIVATE Qt6::Quick ${SWS_STATIC_LIBRARIES} ${AV_STATIC_LIBRARIES})
target_link_options(veyra-thumbnails PRIVATE "SHELL:${av_link_options}" "LINKER:-exported_symbol,__ZN5veyra2ui17ThumbnailProvider*")
qt_add_executable(Veyra MACOSX_BUNDLE main.cpp FileJobs.cpp FileJobs.h CaptureAudioMonitor.mm CaptureRates.mm WindowGeometry.mm DesktopCapture.h DesktopCapture.mm)
target_link_libraries(Veyra PRIVATE veyra-thumbnails)
set_source_files_properties(CaptureAudioMonitor.mm CaptureRates.mm WindowGeometry.mm DesktopCapture.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
set_property(TARGET Veyra PROPERTY OBJCXX_STANDARD 20)
target_sources(Veyra PRIVATE ../../src/ui/PlaylistModel.cpp ../../include/veyra/ui/PlaylistModel.h ../../src/ui/UiLanguage.cpp)
target_include_directories(Veyra PRIVATE ../../include)
target_compile_definitions(Veyra PRIVATE VEYRA_VERSION="${PROJECT_VERSION}")
target_link_libraries(Veyra PRIVATE Qt6::Quick Qt6::Multimedia "-framework AppKit" "-framework AVFoundation" "-framework CoreMedia" "-framework CoreVideo" "-framework CoreGraphics" "-framework AudioToolbox" "-framework ScreenCaptureKit")
target_sources(Veyra PRIVATE AppleCaptureUpscale.h AppleCaptureUpscale.mm)
set_source_files_properties(AppleCaptureUpscale.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
target_link_libraries(Veyra PRIVATE Qt6::GuiPrivate Qt6::MultimediaPrivate
    "-framework IOSurface" "-framework Metal" "-framework VideoToolbox")
set_target_properties(Veyra PROPERTIES MACOSX_BUNDLE_GUI_IDENTIFIER org.veyra.media
    MACOSX_BUNDLE_SHORT_VERSION_STRING "${PROJECT_VERSION}"
    MACOSX_BUNDLE_INFO_PLIST "${CMAKE_CURRENT_SOURCE_DIR}/Info.plist.in")
file(GLOB_RECURSE shared_qml CONFIGURE_DEPENDS LIST_DIRECTORIES false "${PROJECT_SOURCE_DIR}/qml/Veyra/*")
qt_add_resources(Veyra shared_ui PREFIX "/ui" BASE "${PROJECT_SOURCE_DIR}/qml" FILES ${shared_qml})
qt_add_resources(Veyra shared_language PREFIX "/i18n" BASE "${PROJECT_SOURCE_DIR}/i18n"
    FILES "${PROJECT_SOURCE_DIR}/i18n/catalog.json")
find_package(Qt6 REQUIRED COMPONENTS ShaderTools)
qt_add_shaders(Veyra mac_preview_shaders GLSL "150,300es" PREFIX "/mac"
    FILES hdmi_denoise.frag hdmi_fxaa.frag hdmi_beauty.frag)
qt_add_resources(Veyra mac_backend PREFIX "/mac" FILES MacBackend.qml)
add_dependencies(Veyra veyra-media)
if(VEYRA_RP_CHIAKI_SOURCE_DIR)
    set(VEYRA_ROOT "${PROJECT_SOURCE_DIR}")
    include("${VEYRA_ROOT}/cmake/VeyraRemotePlay.cmake")
    target_sources(Veyra PRIVATE GameDisplay.mm GameSamples.cpp Ps5Pairings.mm RemoteSession.cpp RemoteSession.h)
    set_source_files_properties(GameDisplay.mm Ps5Pairings.mm PROPERTIES COMPILE_OPTIONS "-fobjc-arc")
    target_compile_definitions(Veyra PRIVATE VEYRA_MAC_REMOTEPLAY)
    target_link_libraries(Veyra PRIVATE veyra_remoteplay_chiaki "-framework AppKit"
        "-framework AudioToolbox" "-framework CoreMedia" "-framework QuartzCore" "-framework GameController" "-framework Security")
    find_package(SDL3 3.4.14 EXACT QUIET CONFIG COMPONENTS SDL3-static)
    if(TARGET SDL3::SDL3-static)
        target_sources(Veyra PRIVATE ../../src/remoteplay/ControllerInput.cpp)
        target_compile_definitions(Veyra PRIVATE VEYRA_MAC_SDL_GAMEPAD)
        target_link_libraries(Veyra PRIVATE SDL3::SDL3-static)
        if(BUILD_TESTING)
            add_executable(veyra-mac-controller-test ../../tests/macos/ControllerInputTest.cpp
                ../../src/remoteplay/ControllerInput.cpp)
            target_link_libraries(veyra-mac-controller-test PRIVATE veyra_remoteplay_core SDL3::SDL3-static Qt6::Core)
            add_test(NAME remoteplay-virtual-controller COMMAND veyra-mac-controller-test)
        endif()
    endif()
    if(BUILD_TESTING)
        add_executable(veyra-game-sample-test ../../tests/macos/GameSamplesTest.cpp GameSamples.cpp)
        target_include_directories(veyra-game-sample-test PRIVATE . ${AV_INCLUDE_DIRS})
        target_link_directories(veyra-game-sample-test PRIVATE ${AV_STATIC_LIBRARY_DIRS})
        target_link_options(veyra-game-sample-test PRIVATE "SHELL:${av_link_options}")
        target_link_libraries(veyra-game-sample-test PRIVATE veyra_remoteplay_core ${AV_STATIC_LIBRARIES}
            "-framework CoreMedia" "-framework CoreVideo" "-framework VideoToolbox")
        foreach(codec IN ITEMS h264 hevc)
            set(sample "${CMAKE_CURRENT_BINARY_DIR}/remoteplay-sample.${codec}")
            add_test(NAME mac-remote-${codec}-fixture
                COMMAND "${FFMPEG_TOOL}" -nostdin -v error -y
                    -f lavfi -i testsrc2=size=1280x720:rate=60
                    -frames:v 60 -pix_fmt yuv420p -c:v "${codec}_videotoolbox"
                    -allow_sw 1 -g 30 -bf 0 -force_key_frames 0,0.5 -b:v 2M
                    -f "${codec}" "${sample}")
            set_tests_properties(mac-remote-${codec}-fixture PROPERTIES
                FIXTURES_SETUP mac-remote-${codec}-sample)
            add_test(NAME mac-remote-${codec}-decode
                COMMAND veyra-game-sample-test "${sample}" "${codec}")
            add_test(NAME mac-remote-${codec}-recover
                COMMAND veyra-game-sample-test "${sample}" "${codec}" --recover)
            set_tests_properties(mac-remote-${codec}-decode mac-remote-${codec}-recover
                PROPERTIES FIXTURES_REQUIRED mac-remote-${codec}-sample)
        endforeach()
        add_executable(veyra-remote-core-test ../../tests/remoteplay/CoreTests.cpp)
        target_link_libraries(veyra-remote-core-test PRIVATE veyra_remoteplay_core)
        add_test(NAME mac-remote-core COMMAND veyra-remote-core-test)
        add_executable(veyra-game-clock-test ../../tests/macos/GameClockTest.cpp)
        target_include_directories(veyra-game-clock-test PRIVATE . ../../include)
        add_test(NAME mac-two-hour-clock-model COMMAND veyra-game-clock-test)
    endif()
endif()
set_property(TARGET Veyra APPEND PROPERTY LINK_DEPENDS "$<TARGET_FILE:veyra-media>" "${FFMPEG_TOOL}")
add_custom_command(TARGET Veyra POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_BUNDLE_CONTENT_DIR:Veyra>/Helpers"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different "$<TARGET_FILE:veyra-media>" "${FFMPEG_TOOL}" "$<TARGET_BUNDLE_CONTENT_DIR:Veyra>/Helpers"
    VERBATIM)
if(BUILD_TESTING)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    target_link_libraries(Veyra PRIVATE Qt6::Test)
    target_sources(Veyra PRIVATE ../../tests/macos/SharedUiCheck.cpp)
    target_compile_definitions(Veyra PRIVATE VEYRA_UI_TEST)
    add_executable(veyra-export-timeline ../../tests/unit/ExportTimelineTests.cpp)
    target_include_directories(veyra-export-timeline PRIVATE ../../include)
    add_test(NAME mac-export-timeline COMMAND veyra-export-timeline)
    qt_add_executable(veyra-playback-probe ../../tests/macos/PlaybackProbe.cpp)
    target_link_libraries(veyra-playback-probe PRIVATE Qt6::Multimedia Qt6::Gui)
endif()
