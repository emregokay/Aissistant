import { Injectable, type CanActivate } from "@nestjs/common";
@Injectable()
export class RateLimitGuard implements CanActivate { canActivate(): boolean { return true; } }
