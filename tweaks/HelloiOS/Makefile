# HelloiOS: sample Logos tweak for iOS 16.5 (SDK at $(THEOS)/sdks/iPhoneOS16.5.sdk).

THEOS ?= $(HOME)/theos

# Rootless (/var/jb) by default. Build rootful with:
#   make package THEOS_PACKAGE_SCHEME=
THEOS_PACKAGE_SCHEME ?= rootless

TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

# Must be set before common.mk is included: package.mk reads it at parse time.
INSTALL_TARGET_PROCESSES = SpringBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HelloiOS

HelloiOS_FILES = Tweak.x
HelloiOS_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
