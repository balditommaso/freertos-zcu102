/* entry point */
.section .text.start, "ax"                  # "ax " means allocatable and executable
.global _start                              # entry of the linker script
.type _start, @function

_start:

/* init the global pointer */
.option push                                # save the current assembler options
.option norelax                             # linker must not rewrite this pair to use gp
    lla     gp, __global_pointer$ 
.option pop                                 # restore the previous assembler options

/* prepare for cluster execution */
#if defined(CONFIG_CLUSTER)
    csrr    a0, 0xf14                      # read the CSR (10.10 manual)
    andi    a1, a0, 0x1f                   # extract core ID from CSR
    srli    a0, a0, 5                      # extract cluster ID from CSR
    li      a2, 31                         # FC Cluster ID (pulp_soc.sv)
    bne     a2, a0, cluster_exec_loop      # if not FC -> branch to cluster_exec_loop
#endif

/* init stack pointer */
    la      sp, __stack_top

/* set vector table address */
    la      a0, __vector_start
    ori     a0, a0, 1                           # enable vectored mode (hardcoded anyway for RI5CY)
    csrw    mtvec, a0  

/* clear the bss segment */
    la      t0, __bss_start
    la      t1, __bss_end
1:
    bgeu    t0, t1, 2f                         # check if t0 >= t1, if yes -> branch to 2
    sw      zero, 0(t0)
    addi    t0, t0, 4
    j       1b      
2:      

# .data: no copy, the loader writes it in place (LMA == VMA, or a hardware alias of it) 

/* init c library */
#if defined(__PULP_USE_LIBC)
    la      a0, __libc_fini_array                # load address of __libc
    call    atexit                             # register __libc_fini_array with atexit
    call    __libc_init_array                  # call __libc_init_array to initialize the C
#endif

/* call the main function */
    li      a0, 0                                # argc = 0
    li      a1, 0                                # argv = NULL
    call    main                               # call main(argc, argv, envp)
    tail    exit                               # call exit(main(...))


.size  _start, .-_start

.global _init
.type   _init, @function
.global _fini
.type   _fini, @function
_init:
_fini:
 /* These don't have to do anything since we use init_array/fini_array. Prevent
    missing symbol error */
	ret
.size  _init, .-_init
.size _fini, .-_fini