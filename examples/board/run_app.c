#include <stddef.h>
#include <stdint.h>

#include "picoruby.h"
#if defined(PICORB_VM_MRUBY)
#include <task.h>
#endif
#include "app.c"

#if defined(PICORB_VM_MRUBY)
extern mrb_state *global_mrb;
#else
void mrbc_machine_init(mrbc_vm *vm);
#endif

void
example_run_app(uint8_t *heap, size_t heap_size)
{
#if defined(PICORB_VM_MRUBYC)
  PICORB_ESTALLOC_MRUBYC_INIT(heap, heap_size);
  mrbc_init(heap, heap_size);
  mrbc_tcb *tcb = mrbc_create_task(app, 0);
  picoruby_init_require(&tcb->vm);
  mrbc_machine_init(&tcb->vm);
  picoruby_load_model_by_name("machine");
  mrbc_run();
#else
  mrb_state *mrb = mrb_open_with_custom_alloc(heap, heap_size);
  global_mrb = mrb;
  mrc_ccontext *cc = mrc_ccontext_new(mrb);
  mrb_value task = mrc_create_task(cc, mrb_read_irep(mrb, app), mrb_str_new_lit(mrb, "app"),
                                   mrb_nil_value(), mrb_obj_value(mrb->top_self));
  mrb_task_run(mrb);
  mrb_value result = mrb_task_value(mrb, task);
  if (mrb_exception_p(result)) {
    mrb->exc = mrb_obj_ptr(result);
  }
  if (mrb->exc) {
    mrb_print_error(mrb);
  }
#endif
}
