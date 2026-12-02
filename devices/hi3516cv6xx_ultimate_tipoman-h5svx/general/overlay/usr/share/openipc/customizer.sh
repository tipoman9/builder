#!/bin/sh
#
# Perform basic settings on a known IP camera
#
#
# Set sensor: named here so the first boot does not have to probe for it
#
fw_setenv sensor imx335
#
# Set custom upgrade url
#
fw_setenv upgrade 'https://github.com/OpenIPC/builder/releases/download/latest/hi3516cv6xx_ultimate_tipoman-h5svx-nor.tgz'
#
# Set wlan device: the AIC8800D80 USB dongle (a69c:8d80) is the client radio
#
fw_setenv wlandev aic8800-generic-usb
#
#
# Set custom majestic settings
#
# The IMX335 is wired with two MIPI lanes; the osdrv configs are four-lane.
#
cli -s .isp.sensorConfig /etc/sensors/imx335_i2c_5M_2lane.ini
#
# IR-cut: a two-input H-bridge on GPIO0_1 (1) and GPIO1_1 (9), the pair the
# stock hw.cfg names (ircut_gpio_p/n). It needs both inputs driven; a lone pin
# with the other left as an input does not move it.
#
cli -s .nightMode.irCutPin1 1
cli -s .nightMode.irCutPin2 9
#
exit 0
