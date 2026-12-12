# LearnTZ vendored copy of `video_thumbnail` 0.5.6

This directory is a vendored copy of the pub.dev package
[`video_thumbnail` 0.5.6](https://pub.dev/packages/video_thumbnail)
(license: see `LICENSE` in this directory), wired into the app via
`dependency_overrides` in the root `pubspec.yaml`.

## Why it exists

Upstream 0.5.6 is the latest publish, but its `android/build.gradle` uses
the removed `jcenter()` repository and an AGP 4.1.0 buildscript classpath.
Under Gradle 9.5 / AGP 9.1.1 the script fails to evaluate, which cascaded
into Flutter's auto-applied Kotlin plugin failing with
“'kotlin-android' plugin requires one of the Android Gradle plugins”.
No compatible upstream release exists yet.

## What changed vs upstream

Only `android/build.gradle` was modernized (see the comment at the top of
that file). The Java sources (`VideoThumbnailPlugin.java`), the Dart API
(`lib/video_thumbnail.dart`), iOS sources, tests, pubspec identity
(name/version 0.5.6) are unchanged from upstream.

Diff to verify:

```bash
diff -r ~/.pub-cache/hosted/pub.dev/video_thumbnail-0.5.6 third_party/video_thumbnail \
  -x example
```

## Removal condition

When upstream publishes a release whose Android build evaluates under
Gradle 9.x / AGP 9.x, delete this directory and the `video_thumbnail`
entry under `dependency_overrides` in the root `pubspec.yaml`, then run
`flutter pub get`.
