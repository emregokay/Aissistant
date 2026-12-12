import type { z } from "zod";

// Keys fieldErrors by the FULL dotted path (`lines.2.quantity`): z.flattenError collapses
// nested issues into their first segment and the client could not point at the field.
export function flattenIssues(error: z.ZodError, prefix?: string): { formErrors: string[]; fieldErrors: Record<string, string[]> } {
  const formErrors: string[] = [];
  const fieldErrors: Record<string, string[]> = {};
  for (const issue of error.issues) {
    const path = [prefix, ...issue.path.map(String)].filter(Boolean).join(".");
    if (path === "") formErrors.push(issue.message);
    else (fieldErrors[path] ??= []).push(issue.message);
  }
  return { formErrors, fieldErrors };
}
