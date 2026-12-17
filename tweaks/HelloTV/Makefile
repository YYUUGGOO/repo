# HelloTV: sample Logos tweak for tvOS 12.4 (SDK at $(THEOS)/sdks/AppleTVOS12.4.sdk).

THEOS ?= $(HOME)/theos

# Rootful by default (empty scheme). Build rootless with:
#   make package THEOS_PACKAGE_SCHEME=rootless
THEOS_PACKAGE_SCHEME ?=

TARGET := appletv:clang:12.4:12.0
ARCHS = arm64

# The Logos "internal" generator does not reference CydiaSubstrate, so the
# iOS-platform substrate .tbd that ships with Theos is never linked into tvOS.
HelloTV_LOGOS_DEFAULT_GENERATOR = internal

# Must be set before common.mk is included: package.mk reads it at parse time.
INSTALL_TARGET_PROCESSES = PineBoard

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = HelloTV

HelloTV_FILES = Tweak.x
# The 12.4 SDK ships old-style module maps (usr/include/mach-o/module.map) that the
# Xcode 26 clang rejects as errors under Theos' -Werror. Theos appends -fmodules after
# per-tweak CFLAGS, so the supported switch is USE_MODULES. -Werror stays on.
HelloTV_USE_MODULES = no
HelloTV_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
