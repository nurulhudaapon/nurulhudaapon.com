/* wasm32 has no setjmp/longjmp without exception handling; libaom only longjmps
 * on fatal errors (OOM, bad parameters), which then trap instead. */
#ifndef ZX_SETJMP_SHIM_H_
#define ZX_SETJMP_SHIM_H_
typedef int jmp_buf[1];
#define setjmp(env) ((void)(env), 0)
#define longjmp(env, val) __builtin_trap()
#endif
