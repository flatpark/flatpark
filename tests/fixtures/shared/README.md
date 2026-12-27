Fixtures for tests/registry/test_shared_extensions.sh: a shared extension
(`build.shared`, with its build stand-in) and an app that uses it the way
docs/packagers/extensions.md#using-a-shared-extension describes. The test
copies both into a scratch registry and breaks one thing at a time.

`com.example.MiseConsumer` uses org.flatpark.Mise the way
docs/packagers/toolchains.md describes; it is copied in only for its own
checks.
