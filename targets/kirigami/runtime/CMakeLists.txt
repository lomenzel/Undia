
cmake_minimum_required(VERSION 3.20)
project(undia_kirigami LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

if(NOT UNDIA_CORE_ARCHIVE)
    message(FATAL_ERROR "UNDIA_CORE_ARCHIVE (translated core .a) is required")
endif()
set(UNDIA_APP_NAME "undia-kirigami-runtime" CACHE STRING "Output binary name")

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2)

qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(undia_app src/main.cpp)

qt_add_qml_module(undia_app
    URI Undia.Runtime
    VERSION 1.0
    QML_FILES
        src/qml/Main.qml
        src/qml/UndiaNode.qml
    SOURCES
        src/AppBridge.cpp
        src/AppBridge.hpp
        src/StorageManager.cpp
        src/StorageManager.hpp
        src/ValueCodec.hpp
        src/app_interface.hpp
)

target_include_directories(undia_app PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/include
    ${CMAKE_CURRENT_SOURCE_DIR}/src
)

target_link_options(undia_app PRIVATE -rdynamic)

target_link_libraries(undia_app PRIVATE
    Qt6::Core Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2
    "${UNDIA_CORE_ARCHIVE}"
    ${CMAKE_DL_LIBS}
)

qt_add_executable(undia_fuzz
    src/fuzz_main.cpp
    src/AppBridge.cpp
    src/AppBridge.hpp
    src/StorageManager.cpp
    src/StorageManager.hpp
    src/ValueCodec.hpp
    src/app_interface.hpp
)

target_include_directories(undia_fuzz PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/include
    ${CMAKE_CURRENT_SOURCE_DIR}/src
)

target_link_options(undia_fuzz PRIVATE -rdynamic)

target_link_libraries(undia_fuzz PRIVATE
    Qt6::Core Qt6::Qml
    "${UNDIA_CORE_ARCHIVE}"
    ${CMAKE_DL_LIBS}
)

set_target_properties(undia_app PROPERTIES OUTPUT_NAME "${UNDIA_APP_NAME}")
set_target_properties(undia_fuzz PROPERTIES OUTPUT_NAME "undia-kirigami-fuzz")
install(TARGETS undia_app undia_fuzz RUNTIME DESTINATION bin)

