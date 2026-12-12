/// `failed` rows stay visible and are not retried until the user edits the
/// entity again.
enum OutboxState { pending, failed }
