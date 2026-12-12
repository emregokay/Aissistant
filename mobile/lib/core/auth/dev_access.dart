/// Dev flavor only: the `X-Api-Key` value, or null (every other build).
/// Injected from `AppEnv` by the composition root.
final class DevAccess {
  const DevAccess(this.apiKey);
  final String? apiKey;
}
