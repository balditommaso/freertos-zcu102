/* Linker script for the FC of PULP-open on the ZCU102 (FreeRTOS). */

OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
    /* up to 0x1C07FC00: the top 1 KB is the UART boot ROM's buffer */
    L2         : ORIGIN = 0x1c000004, LENGTH = 0x1c07fc00 - 0x1c000004
    L2_aliased : ORIGIN = 0x00000004, LENGTH = 0x00003ffc   /* the FC's view of 0x0: alias of L2 */
    L1         : ORIGIN = 0x10000004, LENGTH = 0x0000fffc   /* cluster TCDM (64 KB) */
    L1_aliased : ORIGIN = 0x00000004, LENGTH = 0x0000fffc   /* a cluster core's view of 0x0: alias of L1 */
}

/*
The FC has no instruction cache: it fetches every instruction from L2. So FC code goes in L2
private bank 0 and FC data in private bank 1, and the two never compete for the same bank.
Cluster code and data go in the shared banks, to keep the small private banks for the FC and to
avoid contention between the cluster's instruction cache refills and the FC.

Memory map (addresses as the FC sees them):

  L2 private bank 0: FC code
  0x1c000000  +---------------------------------+
              | 4 bytes kept free               |  through the 0x0 alias this is NULL
  0x1c000004  | .data_fc   tiny FC data         |  used through the 0x0 alias; usually empty
              | .init                           |  usually empty
              |   ... unused (~2 KB) ...        |
  0x1c000800  +---------------------------------+  __vector_start (mtvec, 256-byte aligned)
              | .vectors   interrupt table      |  32 slots x 4 bytes: irq n -> 0x1c000800 + 4*n
              |                                 |  slot 10 (0x1c000828) = timer = FreeRTOS tick
  0x1c000880  +---------------------------------+  __boot_address: make run jumps here
              | .text      _start (crt0) first, |
              |            then all the code    |
              | .fini                           |
              +---------------------------------+

  L2 private bank 1: FC data
  0x1c008000  +---------------------------------+  (or later, if the code overflows bank 0)
              | .rodata                         |  constants, strings
              | .preinit/.init/.fini_array      |  constructor tables (newlib)
              | .data      initialized globals  |
              |            .sdata               |  small globals, reached through gp
              | .bss       zeroed by crt0       |  .sbss first, right after .sdata (gp window)
              | .heap      ucHeap (system.c)    |  malloc / FreeRTOS heap_3, through _sbrk()
              | .stack     __stack_size         |  grows down from __stack_top: main's stack,
              |                                 |  then FreeRTOS's interrupt stack
              +---------------------------------+

  L2 shared banks: cluster (only with the CLUSTER block at the end)
  0x1c010000  +---------------------------------+
              | .l2_data   cluster code, data   |
              |            shared FC/cluster    |
              | load copy of .data_l1           |  the FC copies it into L1 before
              |                                 |  starting the cluster
              |   ... free ...                  |
  0x1c07fc00  +---------------------------------+  end of the L2 region
              | UART boot ROM buffer (1 KB)     |  not usable: make run loads through it
  0x1c080000  +---------------------------------+

  L1, cluster TCDM (64 KB): cluster data (only with the CLUSTER block)
  0x10000000  +---------------------------------+  a cluster core also sees it at 0x0
              | .data_l1   cluster variables    |  copied from L2 by the FC
              | L1 heap    __heapsram_start ... |  the rest of L1
  0x10010000  +---------------------------------+
*/

SECTIONS
{
    /* ---- sizes: override with -Wl,--defsym,__stack_size=0x1000 ---- */
    __boot_address = 0x1c000880;                 /* right after the 128-byte vector table */
    __stack_size = DEFINED(__stack_size) ? __stack_size : 0x800;
    /* The heap size is not set here: system.c reserves the heap as an array (see .heap). */

    /* ==== L2 private bank 0 (0x1c000000 - 0x1c007fff): FC code ==== */

    .data_fc : ALIGN(4)                          /* tiny FC data, reached through the 0x0 alias */
    {
        . = ALIGN(16);
        *(.data_fc .data_fc.*)
        . = ALIGN(16);
        __l1FcShared_start = .;
        *(.l1Fc .l1Fc.*)
        __l1FcShared_end = .;
    } > L2_aliased AT> L2
    __l1FcShared_size = __l1FcShared_end - __l1FcShared_start;

    .init : ALIGN(4)
    {
        KEEP(*(.init))
    } > L2

    .vectors MAX(0x1c000800, ALIGN(256)) :       /* mtvec: 256-byte aligned, 32 x 4 bytes */
    {
        __vector_start = .;
        KEEP(*(.vectors))
    } > L2
    ASSERT(__vector_start + 0x80 <= __boot_address, ".vectors overlaps .text")

    .text __boot_address :
    {
        _stext = .;
        KEEP(*(.text.start))                     /* crt0's _start: must be first */
        *(.text .text.*)
        _etext = .;
    } > L2

    .fini : ALIGN(4)
    {
        KEEP(*(.fini))
    } > L2

    /* ==== L2 private bank 1 (0x1c008000 - 0x1c00ffff): FC data ====
       Each section's address is written as ALIGN(n), i.e. "right after the previous one".
       Without it, an empty .rodata would leave the next sections in bank 0. */

    .rodata MAX(0x1c008000, ALIGN(4)) :
    {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
    } > L2

    /* constructor / destructor tables, walked by newlib's __libc_init_array (crt0) */
    .preinit_array ALIGN(4) :
    {
        PROVIDE_HIDDEN(__preinit_array_start = .);
        KEEP(*(.preinit_array))
        PROVIDE_HIDDEN(__preinit_array_end = .);
    } > L2

    .init_array ALIGN(4) :
    {
        PROVIDE_HIDDEN(__init_array_start = .);
        KEEP(*(SORT(.init_array.*)))
        KEEP(*(.init_array))
        PROVIDE_HIDDEN(__init_array_end = .);
    } > L2

    .fini_array ALIGN(4) :
    {
        PROVIDE_HIDDEN(__fini_array_start = .);
        KEEP(*(SORT(.fini_array.*)))
        KEEP(*(.fini_array))
        PROVIDE_HIDDEN(__fini_array_end = .);
    } > L2

    .data ALIGN(4) :
    {
        *(.data .data.*)
        __global_pointer$ = . + 0x800;           /* gp reaches +-2 KB: covers .sdata + .sbss */
        *(.sdata .sdata.*)
    } > L2

    .bss ALIGN(4) (NOLOAD) :
    {
        __bss_start = .;                         /* crt0 zeroes [__bss_start, __bss_end) */
        *(.sbss .sbss.*)
        *(.bss .bss.*)
        *(COMMON)
        . = ALIGN(4);                            /* crt0 clears 4 bytes at a time */
        __bss_end = .;
    } > L2

    /* The heap is the array ucHeap[configTOTAL_HEAP_SIZE] that system.c puts in section .heap.
       FreeRTOS uses heap_3.c (pvPortMalloc -> malloc), and newlib's malloc grows through _sbrk()
       inside [__heap_start, __heap_end). NOLOAD: the loader doesn't send the zeros. */
    .heap ALIGN(16) (NOLOAD) :
    {
        __heap_start = .;
        KEEP(*(.heap))
        . = ALIGN(16);
        __heap_end = .;
    } > L2

    .stack ALIGN(16) (NOLOAD) :                  /* RISC-V ABI: sp 16-byte aligned */
    {
        __stack_bottom = .;
        . += __stack_size;
        __stack_top = .;                         /* main's stack, then FreeRTOS's IRQ stack */
        __freertos_irq_stack_top = .;
    } > L2

    /* ==== CLUSTER (CONFIG_CLUSTER=y): uncomment the block below ====

       To enable it, delete the two lines marked "CLUSTER BEGIN" and "CLUSTER END". The block has
       no comments inside, because a comment can't contain another one. What each part does:

       .l2_data      L2 shared banks, from 0x1c010000: the cluster's code (the cluster has an
                     instruction cache that refills from here) and data shared by FC and cluster.
                     __l2_data_end marks where it ends, and keeps the section even when empty.

       .data_l1      initial values of the cluster's L1 variables (PI_CL_L1 in link.h puts them in
                     .l1cluster_g). It runs in L1 (> L1) but is stored in L2 right after .l2_data
                     (AT(...)): L1 is empty at power-up, and the FC copies these bytes into L1
                     before starting the cluster (fc_to_cl_delegate.c, using the three
                     __l1_preload_* symbols).

       __heapsram_*  the rest of L1, after the preloaded data: the cluster's L1 heap
                     (fc_to_cl_delegate.c hands it to the cluster's allocator).

       crt0.S must also enable its cluster check (#if defined(CONFIG_CLUSTER)), and the FC driver
       points the cluster cores at _start.

    CLUSTER BEGIN

    .l2_data MAX(0x1c010000, ALIGN(16)) :
    {
        *(.cluster.text .cluster.text.*)
        *(.l2_data .l2_data.*)
        *(.data_fc_shared .data_fc_shared.*)
        . = ALIGN(16);
        __l2_data_end = .;
    } > L2

    .data_l1 ORIGIN(L1) : AT(__l2_data_end)
    {
        . = ALIGN(16);
        __l1_preload_start = .;
        *(.data_tiny_l1 .data_tiny_l1.*)
        *(.l1cluster_g .l1cluster_g.*)
        *(.data_l1 .data_l1.*)
        . = ALIGN(16);
        __l1_preload_end = .;
    } > L1
    __l1_preload_start_inL2 = LOADADDR(.data_l1) + (__l1_preload_start - ADDR(.data_l1));
    __l1_preload_size       = __l1_preload_end - __l1_preload_start;
    ASSERT(__l2_data_end + SIZEOF(.data_l1) <= ORIGIN(L2) + LENGTH(L2), "L1 preload copy overflows L2")

    __heapsram_start = __l1_preload_end;
    __heapsram_size  = ORIGIN(L1) + LENGTH(L1) - __heapsram_start;

    CLUSTER END */
}
