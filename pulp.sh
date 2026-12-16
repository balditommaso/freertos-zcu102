#!/usr/bin/env bash

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)
export FREERTOS_PROJ_ROOT="$ROOT"
export FREERTOS_CONFIG_FAMILY="pulp"

export CONFIG_TARGET="pulp"

# generic
# export CONFIG_FREERTOS_KERNEL=y
export CONFIG_FREERTOS_CHIP_INCLUDE=PULPissimo
export CONFIG_USE_NEWLIB=y

# generic configurations for FPGAs
export CONFIG_STDIO=uart
export CONFIG_STDIO_UART_DEVICE_ID=0
export CONFIG_STDIO_UART_BAUDRATE=115200
export CONFIG_STDIO_UART_BUFSIZE=256
# constant clock sources
export CONFIG_DRIVER_FLL=n
export CONFIG_DRIVER_CLKDIV=n
export CONFIG_DRIVER_CLKCONST=y
export CONFIG_DRIVER_PLIC=n
export CONFIG_DRIVER_INT=pclint

# compilation options
export CONFIG_CC_LTO=n
export CONFIG_CC_SANITIZE=n
export CONFIG_CC_STACKDBG=n
export CONFIG_CC_MAXSTACKSIZE=1024

export CONFIG_CLUSTER=y