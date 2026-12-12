export const SLOW_REQUEST_MS = 800; export const SLOW_SERVICE_MS = 500; export const SLOW_QUERY_MS = 200;
export const SLOW_HANDLER_MS = 1_000; export const SLOW_EXTERNAL_MS = 2_000;
export const N_PLUS_ONE_THRESHOLD = 15;   // queries per request before N_PLUS_ONE_SUSPECT; a batch route sets ctx.queryBudget
