// Minimal replacement for Android's <cutils/log.h>.
// The engine's ALOGD is only used inside an optional performance-debug macro;
// desktop/embedded builds do not need logcat.
#pragma once
#define ALOGD(...) do {} while (0)
#define ALOGE(...) do {} while (0)
#define ALOGI(...) do {} while (0)
#define ALOGW(...) do {} while (0)
