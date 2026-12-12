import { createParamDecorator } from "@nestjs/common";
import { Errors } from "#core/errors/index.js";
import { getContext, requireContext, type RequestContext } from "./request-context.js";

export const Ctx = createParamDecorator((): RequestContext => requireContext());
/** The authenticated actor; valid only behind AuthGuard. */
export const CurrentActor = createParamDecorator(() => {
  const actor = getContext()?.actor;
  if (!actor) throw Errors.unauthorized("TOKEN_MISSING");
  return actor;
});
