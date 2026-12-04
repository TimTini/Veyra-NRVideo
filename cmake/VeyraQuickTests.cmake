# The same Qt Quick Test executable is used with each platform's staged QML.
find_package(Qt6 COMPONENTS QuickTest)
if(TARGET Qt6::QuickTest)
    add_executable(veyra_qml_quick_tests "${PROJECT_SOURCE_DIR}/tests/qml/QuickSmokeTests.cpp")
    set_target_properties(veyra_qml_quick_tests PROPERTIES AUTOMOC ON)
    target_compile_features(veyra_qml_quick_tests PRIVATE cxx_std_20)
    target_link_libraries(veyra_qml_quick_tests PRIVATE Qt6::Qml Qt6::Quick Qt6::QuickTest)
endif()
