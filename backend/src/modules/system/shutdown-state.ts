let shuttingDown = false;
export const isShuttingDown = (): boolean => shuttingDown;
export const markShuttingDown = (): void => { shuttingDown = true; };
