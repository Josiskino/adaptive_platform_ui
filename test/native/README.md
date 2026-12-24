# Avatar loader regression test

Run from the repository root on macOS with the Xcode command line tools installed.
This standalone Swift test uses a local URL protocol and a generated JPEG. It
requires no simulator, external server, or additional package.

```sh
output="$(mktemp -d)"
swiftc ios/adaptive_platform_ui/Sources/adaptive_platform_ui/AvatarLoader.swift \
  test/native/AvatarLoaderTests.swift -o "$output/avatar-tests" && "$output/avatar-tests"
```

The test checks request sharing within one loader, aspect-fill thumbnail size,
cache reuse, retry after failure and cancellation when the loader is released.
It runs separately from `flutter test`. The request count and image dimensions
are deterministic checks. Frame timing and peak memory require device profiling.
