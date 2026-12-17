# ScreenSaverClockSettings: the settings app. Built as a subproject of the tweak, so it is
# staged into the same package and installed to /Applications.

THEOS ?= $(HOME)/theos

THEOS_PACKAGE_SCHEME ?=

TARGET := appletv:clang:latest:15.0
ARCHS = arm64

APPLICATION_NAME = ScreenSaverClockSettings

ScreenSaverClockSettings_FILES = main.m SSCAppDelegate.m SSCRootViewController.m \
	SSCSettingsListViewController.m SSCDetailViewControllers.m SSCSettingsStore.m \
	SSCPreviewView.m SSCValueCell.m ../Shared/SSCSettings.m ../Shared/SSCClockView.m
ScreenSaverClockSettings_CFLAGS = -fobjc-arc
ScreenSaverClockSettings_FRAMEWORKS = UIKit QuartzCore CoreGraphics
ScreenSaverClockSettings_CODESIGN_FLAGS = -SEntitlements.plist
ScreenSaverClockSettings_INSTALL_PATH = /Applications
# build/Resources is produced by scripts/build_app_assets.sh (Assets.car + Info.plist).
ScreenSaverClockSettings_RESOURCE_DIRS = build/Resources

include $(THEOS)/makefiles/common.mk
include $(THEOS_MAKE_PATH)/application.mk

before-all::
	@sh ../scripts/build_app_assets.sh "$(CURDIR)" "$(CURDIR)/build"
