/* picoruby-multicore: VM glue only.
 *
 * This file is compiled into libmruby, which does not carry the board SDK's
 * include paths, so it must not include any SDK header. The worker (the
 * MULTICORE_* functions declared in include/multicore.h) lives in
 * ports/<board>/multicore.c and is compiled by the board's firmware build
 * definition (the posix port is compiled here).
 *
 * The glue is thin and never raises: every method returns a status, a String
 * or nil, and mrblib/multicore.rb turns those into Ruby values and
 * Multicore::Error, so both VMs share one Ruby layer.
 */
#include <string.h>

#include "../include/multicore.h"

#define MC_NAME_MAX 64
#define MC_NAMES_MAX 512

#if defined(PICORB_VM_MRUBY)
#include "mruby/multicore.c"
#elif defined(PICORB_VM_MRUBYC)
#include "mrubyc/multicore.c"
#endif
