
SRCS += $(dir)/crt0.S
SRCS += $(dir)/system.c
SRCS += $(dir)/vectors.S
ifeq ($(CONFIG_CLUSTER),y)
SRCS += $(dir)/cluster.S
CV_CPPFLAGS += -DCONFIG_CLUSTER
endif

ifeq ($(CONFIG_CLUSTER),y)
SRCS += $(dir)/cluster.S
endif

ifeq ($(CONFIG_USE_NEWLIB),y)
CV_CPPFLAGS += -D__PULP_USE_LIBC
endif

CV_CPPFLAGS += -I$(FREERTOS_PROJ_ROOT)/$(dir)/include
CV_LDFLAGS += -T$(FREERTOS_PROJ_ROOT)/$(dir)/link.ld

