;;; GNU Guix --- Functional package management for GNU
;;; Copyright © 2021 Marius Bakke <marius@gnu.org>
;;; Copyright © 2026 Denis 'GNUtoo' Carikli <GNUtoo@cyberdimension.org>
;;;
;;; This file is part of GNU Guix.
;;;
;;; GNU Guix is free software; you can redistribute it and/or modify it
;;; under the terms of the GNU General Public License as published by
;;; the Free Software Foundation; either version 3 of the License, or (at
;;; your option) any later version.
;;;
;;; GNU Guix is distributed in the hope that it will be useful, but
;;; WITHOUT ANY WARRANTY; without even the implied warranty of
;;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;;; GNU General Public License for more details.
;;;
;;; You should have received a copy of the GNU General Public License
;;; along with GNU Guix.  If not, see <http://www.gnu.org/licenses/>.

(define-module (gnu system images rock-4c-plus)
  #:use-module (gnu bootloader)
  #:use-module (gnu bootloader u-boot)
  #:use-module (gnu image)
  #:use-module (gnu packages linux)
  #:use-module (guix platforms arm)
  #:use-module (gnu services)
  #:use-module (gnu services base)
  #:use-module (gnu services networking)
  #:use-module (gnu system)
  #:use-module (gnu system file-systems)
  #:use-module (gnu system image)
  #:use-module (gnu system linux-initrd)
  #:use-module (srfi srfi-26)
  #:export (rock-4c-plus-barebones-os
            rock-4c-plus-image-type
            rock-4c-plus-barebones-raw-image))

(define rock-4c-plus-barebones-os
  (operating-system
    (host-name "huesca")
    (timezone "Europe/Madrid")
    (locale "en_US.utf8")
    (bootloader (bootloader-configuration
                 (bootloader u-boot-rock-4c-plus-rk3399-bootloader)
                 (targets '("/dev/sda"))))
    (kernel linux-libre)
    (kernel-arguments
     (append
      (list
       ;; After loading the modules it takes a bit of time for the USB key to
       ;; appear. If we don't add rootwait or rootdelay=, we are stuck in the
       ;; initrfamfs because the rootfs was not found. While rootdelay=N will
       ;; wait N seconds, even if the rootfs is already there, using rootwait
       ;; can block indefinitely if some modules are missing.
       "rootdelay=5")))
    ;; Limitations:
    ;; - The M2 connector doesn't work yet with the upstream kernel.
    ;; - USB 1.x doesn't seem to work in u-boot (tested with an USB
    ;;   1.1 HUB).
    ;; So we didn't add support for these.
    (initrd-modules
     (append
      ;;;;;;;;;;;;;;;;;;;;
      ;; Boot from eMMC ;;
      ;;;;;;;;;;;;;;;;;;;;
      (list
       "mmc_block"              ;; CONFIG_MMC_BLOCK
       "phy_rockchip_emmc"      ;; CONFIG_PHY_ROCKCHIP_EMMC
       "sdhci_of_arasan")       ;; CONFIG_MMC_SDHCI_OF_ARASAN
      ;;;;;;;;;;;;;;;;;;;;;;;;
      ;; Boot from microSD  ;;
      ;;;;;;;;;;;;;;;;;;;;;;;;
      (list
       "dw_mmc-rockchip"        ;; CONFIG_MMC_DW_ROCKCHIP
       "fixed"                  ;; CONFIG_REGULATOR_FIXED_VOLTAGE
       "i2c_rk3x"               ;; CONFIG_I2C_RK3X
       "rk808_regulator"        ;; CONFIG_REGULATOR_RK808
       "rk8xx-i2c")             ;; CONFIG_MFD_RK8XX_I2C
      ;;;;;;;;;;;;;;;;;;;;;;;
      ;; Boot from USB 2.0 ;;
      ;;;;;;;;;;;;;;;;;;;;;;;
      (list
       "ehci_platform"          ;; CONFIG_USB_EHCI_HCD_PLATFORM
       "fixed"                  ;; CONFIG_REGULATOR_FIXED_VOLTAGE
       "i2c_rk3x"               ;; CONFIG_I2C_RK3X
       "phy_rockchip_inno_usb2" ;; CONFIG_PHY_ROCKCHIP_INNO_USB2
       "rk808_regulator"        ;; CONFIG_REGULATOR_RK808
       "rk8xx_i2c"              ;; CONFIG_MFD_RK8XX_I2C
       "sd_mod")                ;; CONFIG_BLK_DEV_SD
      ;;;;;;;;;;;;;;;;;;;;;;;
      ;; Boot from USB 3.0 ;;
      ;;;;;;;;;;;;;;;;;;;;;;;
      (list
       "dwc3"                   ;; CONFIG_USB_DWC3
       "dwc3_of_simple"         ;; CONFIG_USB_DWC3_OF_SIMPLE
       "fixed"                  ;; CONFIG_REGULATOR_FIXED_VOLTAGE
       "i2c_rk3x"               ;; CONFIG_I2C_RK3X
       "phy_rockchip_inno_usb2" ;; CONFIG_PHY_ROCKCHIP_INNO_USB2
       "phy_rockchip_typec"     ;; CONFIG_PHY_ROCKCHIP_TYPEC
       "rk808_regulator"        ;; CONFIG_REGULATOR_RK808
       "rk8xx_i2c"              ;; CONFIG_MFD_RK8XX_I2C
       "sd_mod"                 ;; CONFIG_BLK_DEV_SD
       "xhci_hcd"               ;; CONFIG_USB_XHCI_HCD
       "xhci_plat_hcd")         ;; CONFIG_USB_XHCI_PLATFORM
      %base-initrd-modules))
    (file-systems (cons (file-system
                          (device (file-system-label "my-root"))
                          (mount-point "/")
                          (type "ext4"))
                        %base-file-systems))
    (services (append (list
                       (service
                        agetty-service-type
                        (agetty-configuration
                          (extra-options '("-L")) ;no carrier detect
                          ;; Upstream u-boot uses 1500000 as well, so the
                          ;; u-boot-rock-4c-plus-rk3399 inherit it too.
                          (baud-rate "1500000")
                          (term "vt100")
                          (tty "ttyS2")))
                       (service dhcpcd-service-type))
                      %base-services))))

(define rock-4c-plus-image-type
  (image-type
   (name 'rock-4c-plus-raw)
   (constructor (lambda (os)
                  (image
                   (inherit (raw-with-offset-disk-image (expt 2 24)))
                   (name 'rock-4c-plus-disk-image)
                   (operating-system os)
                   (platform aarch64-linux))))))

(define rock-4c-plus-barebones-raw-image
  (image
   (inherit
    (os+platform->image rock-4c-plus-barebones-os aarch64-linux
                        #:type rock-4c-plus-image-type))
   (name 'rock-4c-plus-barebones-raw-image)))

rock-4c-plus-barebones-raw-image
