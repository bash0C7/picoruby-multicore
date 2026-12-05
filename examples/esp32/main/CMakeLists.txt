set(PORT_SRCS "")
if(NOT CMAKE_BUILD_EARLY_EXPANSION)
  file(STRINGS ${BOARD_OUT}/libmruby.txt LIBMRUBY)
  file(STRINGS ${BOARD_OUT}/ports.txt PORT_SRCS)
  file(STRINGS ${BOARD_OUT}/includes.txt BOARD_INCLUDES)
  file(STRINGS ${BOARD_OUT}/defines.txt BOARD_DEFINES)
endif()

idf_component_register(
  SRCS main.c ${CMAKE_CURRENT_LIST_DIR}/../../board/run_app.c ${PORT_SRCS}
  PRIV_REQUIRES esp_timer esp_hw_support spi_flash efuse
)

target_include_directories(${COMPONENT_LIB} PRIVATE ${BOARD_OUT} ${BOARD_INCLUDES})
target_compile_definitions(${COMPONENT_LIB} PRIVATE ${BOARD_DEFINES})
add_prebuilt_library(libmruby ${LIBMRUBY} REQUIRES ${COMPONENT_NAME})
target_link_libraries(${COMPONENT_LIB} PRIVATE libmruby)
