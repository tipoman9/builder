################################################################################
#
# aic8800-openipc
#
################################################################################

AIC8800_OPENIPC_SITE = $(call github,openipc,aic8800,$(AIC8800_OPENIPC_VERSION))
AIC8800_OPENIPC_VERSION = 0e218ed686ee04a3006bb142ca70450dfa72f4d2

AIC8800_OPENIPC_LICENSE = GPL-2.0

# hi3516cv6xx_ultimate_tipoman-h5svx: the driver's top Makefile preallocates
# 1000 RX buffers of 20 KiB (32 KiB slabs) at aic_load_fw load: ~32 MB that a
# camera with majestic and its media pools does not have, and loading it reset
# the board. Allocate on demand.
AIC8800_OPENIPC_MODULE_MAKE_OPTS = CONFIG_PREALLOC_RX_SKB=n

# The driver file-opens its firmware (CONFIG_USE_FW_REQUEST=n) from
# aic_fw_path, /lib/firmware by default, appending the variant directory
# itself, so the blobs must ship in the rootfs or the USB probe fails.
ifeq ($(BR2_PACKAGE_AIC8800_OPENIPC_DC),y)
AIC8800_OPENIPC_FW_DIR = aic8800DC
else ifeq ($(BR2_PACKAGE_AIC8800_OPENIPC_D80),y)
AIC8800_OPENIPC_FW_DIR = aic8800D80
else ifeq ($(BR2_PACKAGE_AIC8800_OPENIPC_D80X2),y)
AIC8800_OPENIPC_FW_DIR = aic8800D80X2
else ifeq ($(BR2_PACKAGE_AIC8800_OPENIPC_AIC8800),y)
AIC8800_OPENIPC_FW_DIR = aic8800
endif

ifneq ($(AIC8800_OPENIPC_FW_DIR),)
define AIC8800_OPENIPC_INSTALL_FW
	$(INSTALL) -d -m 0755 $(TARGET_DIR)/lib/firmware/$(AIC8800_OPENIPC_FW_DIR)
	$(INSTALL) -m 0644 $(@D)/fw/$(AIC8800_OPENIPC_FW_DIR)/* $(TARGET_DIR)/lib/firmware/$(AIC8800_OPENIPC_FW_DIR)/
endef
AIC8800_OPENIPC_POST_INSTALL_TARGET_HOOKS += AIC8800_OPENIPC_INSTALL_FW
endif

$(eval $(kernel-module))
$(eval $(generic-package))
