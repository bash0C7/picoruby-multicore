cmake_minimum_required(VERSION 3.22)
include(${PICO_SDK_PATH}/external/pico_sdk_import.cmake)
project(multicore_example C CXX ASM)
pico_sdk_init()
set_target_properties(pico_malloc PROPERTIES INTERFACE_SOURCES "")

file(STRINGS ${BOARD_OUT}/libmruby.txt LIBMRUBY)
file(STRINGS ${BOARD_OUT}/ports.txt PORT_SRCS)
file(STRINGS ${BOARD_OUT}/includes.txt BOARD_INCLUDES)
file(STRINGS ${BOARD_OUT}/defines.txt BOARD_DEFINES)

add_executable(multicore_example
  main.c
  usb_descriptors.c
  ${CMAKE_CURRENT_LIST_DIR}/../board/run_app.c
  ${PORT_SRCS}
)
target_include_directories(multicore_example PRIVATE ${CMAKE_CURRENT_LIST_DIR} ${BOARD_OUT} ${BOARD_INCLUDES})
target_compile_definitions(multicore_example PRIVATE ${BOARD_DEFINES} PICO_STACK_SIZE=0x1000)
target_link_libraries(multicore_example PRIVATE
  ${LIBMRUBY}
  pico_stdlib
  pico_multicore
  pico_unique_id
  pico_aon_timer
  pico_low_power
  hardware_flash
  tinyusb_device
)
target_link_options(multicore_example PRIVATE
  -Wl,--gc-sections
  -Wl,--wrap=malloc
  -Wl,--wrap=calloc
  -Wl,--wrap=realloc
  -Wl,--wrap=free
  -Wl,--wrap=malloc_usable_size
)
pico_enable_stdio_usb(multicore_example 0)
pico_enable_stdio_uart(multicore_example 0)
pico_add_extra_outputs(multicore_example)
