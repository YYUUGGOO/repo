# ScreenSaverClock: tvOS tweak that overlays a configurable clock on the screensaver, plus
# the settings app (App/) which ships in the same package.
#
# Built against Xcode's appletvos SDK (latest installed, 26.2 here), deployment target 15.0.

THEOS ?= $(HOME)/theos

# Rootful by default (empty scheme). Build rootless with:
#   make package THEOS_PACKAGE_SCHEME=rootless
THEOS_PACKAGE_SCHEME ?=

TARGET := appletv:clang:latest:15.0
ARCHS = arm64

# The Logos "internal" generator does not reference CydiaSubstrate, so the
# iOS-platform substrate .tbd that ships with Theos is never linked into tvOS.
ScreenSaverClock_LOGOS_DEFAULT_GENERATOR = internal

# Must be set before common.mk is included: package.mk reads it at parse time.
INSTALL_TARGET_PROCESSES = PineBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ScreenSaverClock

ScreenSaverClock_FILES = Tweak.x Shared/SSCSettings.m Shared/SSCClockView.m
ScreenSaverClock_CFLAGS = -fobjc-arc
ScreenSaverClock_FRAMEWORKS = UIKit QuartzCore CoreGraphics
include $(THEOS_MAKE_PATH)/tweak.mk

# The settings app is a separate Theos project in App/ (an application, not a library, so it
# cannot be a SUBPROJECT of the tweak). It is built after the tweak and its bundle is staged
# into this project's staging directory, so one .deb carries both.
after-all::
	$(MAKE) -C App all

internal-stage::
	$(MAKE) -C App stage THEOS_STAGING_DIR="$(THEOS_STAGING_DIR)"

internal-clean::
	$(MAKE) -C App clean
