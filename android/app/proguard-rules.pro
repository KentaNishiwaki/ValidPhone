# SPDX-License-Identifier: AGPL-3.0-or-later
# R8 rules for the release build.

# Linphone SDK: the native library calls these classes, fields and methods
# by name over JNI, and the SDK loads some of them by reflection.
-keep class org.linphone.** { *; }
-keep interface org.linphone.** { *; }
-dontwarn org.linphone.**

# Flutter's embedding refers to Play Core (deferred components), which this
# app does not include.
-dontwarn com.google.android.play.core.**
