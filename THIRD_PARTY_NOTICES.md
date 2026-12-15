# Third-party notices

Little Log's own code is covered by [LICENSE](LICENSE). Dependencies retain
their own licenses; the project's MIT license does not relicense them.

- [Resolved dependency notices](licenses/DEPENDENCIES.txt) preserve the license
  texts from the Flutter/Dart packages and iOS source packages used for build 59.
  Update this inventory when changing `pubspec.lock` or either iOS
  `Package.resolved` file. Flutter also bundles package notices in the built app.
- The Gradle wrapper in `android/gradle/wrapper/gradle-wrapper.jar` and its launch
  scripts come from [Gradle](https://github.com/gradle/gradle), licensed under
  [Apache 2.0](licenses/GRADLE-WRAPPER-LICENSE.txt). Copyright Gradle, Inc. and
  contributors. The wrapper downloads the distribution specified in
  `gradle-wrapper.properties`; that distribution includes its own notices.
- Android native SDK dependencies are downloaded during the build. Their
  upstream licenses and notices remain applicable to redistributed binaries.
- The app icons, launch artwork and `assets/branding/` files are Little Log
  project artwork. The two retained migration screenshots show Little Log with
  synthetic data. Nara UI screenshots are excluded from the public source;
  synthetic export fixtures and factual format observations remain available.

Nara Baby, Google, Apple and other product names identify compatible services
or platforms. Their names and marks belong to their respective owners. Little
Log is an independent project.

## WHO Child Growth Standards

The daily reference coefficients in `assets/growth/who_lms.csv` come from the
World Health Organization's weight-for-age, length-for-age and head
circumference-for-age tables. The bundled subset covers ages 0–730 days.
[Source tables](https://github.com/WorldHealthOrganization/anthro/tree/master/data-raw/growthstandards)
