#!/usr/bin/env python3
"""Copy the code of a generated backend tree into a project, by the path each doc names, then lay the overlay on it.

    prepare.py <ai-context> <project> <overlay>

A block belongs to the path in its first-line comment, else to the backticked path of the last heading; a block with no
single path is an excerpt and stays out. The overlay is what the docs name and do not write (see tool/lab/README.md).
Python 3 standard library only.
"""
import os
import re
import shutil
import sys
from collections import defaultdict

ctx, lab, overlay = sys.argv[1:4]
docs = sorted(os.path.join(dp, f) for dp, _, fs in os.walk(os.path.join(ctx, 'examples')) for f in fs if f.endswith('.md'))
docs.append(os.path.join(ctx, 'security', 'csrf.md'))
files = defaultdict(list)
seen = {}
for doc in docs:
    if not os.path.exists(doc):
        continue
    heading, fence, block = '', None, []
    for line in open(doc, encoding='utf-8'):
        if fence is None:
            if line.startswith('#'):
                heading = line
            m = re.match(r'^```(\w*)', line)
            if m:
                fence, block = m.group(1), []
            continue
        if not line.startswith('```'):
            block.append(line)
            continue
        first = block[0] if block else ''
        alias = re.match(r'^// #(core/[\w/-]+)\s*$', first)
        m = re.match(r'^// (\S+\.(?:ts|prisma))(\s.*)?$', first)
        paths = re.findall(r'`([\w./-]+\.(?:ts|prisma))`', heading)
        excerpt = 'excerpt' in heading or bool(m and 'excerpt' in first)
        target = None
        if alias:
            target, block = f'src/{alias.group(1)}.ts', block[1:]
        elif fence == 'prisma':
            target = 'prisma/schema.prisma'
        elif fence in ('ts', 'typescript'):
            if m and not excerpt:
                target = m.group(1)
            elif len(paths) == 1 and not excerpt:
                target = paths[0]
            elif len(paths) == 2 and excerpt:           # "`a.ts` + `b.ts` (excerpt)": one block each, in order
                seen[heading] = seen.get(heading, 0) + 1
                target = paths[seen[heading] - 1] if seen[heading] <= 2 else None
        if target and fence in ('ts', 'typescript') and re.search(r'^// src/\S+\.ts\b', ''.join(block[1:]), flags=re.M):
            part, cur = [], target
            for b in block:                             # one block, two files: split on the path comment
                mm = re.match(r'^// (src/\S+\.ts)\b', b)
                if mm and part:
                    files[cur].append(''.join(part))
                    part, cur = [], mm.group(1)
                part.append(b)
            files[cur].append(''.join(part))
        elif target:
            files[target].append(''.join(block))
        fence = None

for target, parts in sorted(files.items()):
    path = os.path.join(lab, target)
    os.makedirs(os.path.dirname(path) or '.', exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(parts))
# The docs' own entry wins over the overlay's. A tree older than route-contract.md has only excerpts of it, so the overlay's stands in.
doc_main = None
main_path = os.path.join(lab, 'src/main.ts')
if os.path.exists(main_path):
    with open(main_path, encoding='utf-8') as f:
        text = f.read()
    doc_main = text if 'assertEndpointCoverage' in text else None
shutil.copytree(os.path.join(overlay, 'src'), os.path.join(lab, 'src'), dirs_exist_ok=True)
if doc_main:
    with open(main_path, 'w', encoding='utf-8') as f:
        f.write(doc_main)
# A check of code the tree does not have stays out, and the run says so.
for check, code in (('src/lab/contract.ts', 'src/core/security/endpoint-coverage.ts'), ('src/lab/attempts.ts', 'src/core/security/attempts.ts')):
    if not os.path.exists(os.path.join(lab, code)):
        os.remove(os.path.join(lab, check))
with open(os.path.join(overlay, 'prisma', 'models.prisma'), encoding='utf-8') as src, open(os.path.join(lab, 'prisma', 'schema.prisma'), 'a', encoding='utf-8') as dst:
    dst.write(src.read())


def edit(rel, fn):
    path = os.path.join(lab, rel)
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            text = f.read()
        with open(path, 'w', encoding='utf-8') as f:
            f.write(fn(text))


# The rows a project adds, and what a doc gives as prose.
edit('src/infra/cache/namespaces.ts', lambda t: t.replace('"settings:public": {', '"comments:list": { ttlSec: 60, inDegraded: "bypass" },\n  "settings:public": {'))
edit('src/db/extensions/soft-delete.ts', lambda t: t.replace('/* "Contact", "Comment", … */', '"Contact", "Comment"'))
edit('src/db/failure.ts', lambda t: t.replace('/* contacts_tenant_id_email_key: ["email"] */', 'Contact_publicId_key: ["publicId"], Comment_resourceId_fkey: ["contactId"]'))
edit('src/modules/comments/comments.module.ts', lambda t: t.replace('providers: [CommentsService, CommentsRepository]', 'providers: [CommentsService, CommentsRepository, OutboxService]'))
if os.path.exists(os.path.join(lab, 'src/core/security/step-up.guard.ts')):
    edit('src/constants/permissions.ts', lambda t: t + 'export const MIN_REASON_LENGTH = 10;\nexport const riskLevelOf = (_key: PermKey): "NONE" | "MEDIUM" | "HIGH" | "CRITICAL" => "NONE";\n')
SERVICE_REST = '''
  listByResource(resourceId: string, query: ListCommentsQuery, ctx: RequestContext) {
    return timeAsync("SERVICE:comments.listByResource", async () => {
      const resource = await this.resources.requireInReach(this.prisma.db, resourceId, ctx);
      const [rows, total] = await Promise.all([this.repo.findByResource(this.prisma.db, resource.id, query, ctx), this.repo.countByResource(this.prisma.db, resource.id, ctx)]);
      return { rows, total };
    }, { resourceId });
  }

  remove(id: string, ctx: RequestContext) {
    return timeAsync("SERVICE:comments.remove", () => withTx(this.prisma.db, async (tx) => {
      const row = await this.repo.findByPublicId(tx, id, ctx);
      if (!row) throw Errors.notFound("Comment");
      await this.repo.softDelete(tx, row.id);
      await this.outbox.enqueue("comment.deleted", { commentId: row.publicId }, tx);
    }), { id });
  }
}
'''
edit('src/modules/comments/comments.service.ts', lambda t: t.rstrip()[:-1].rstrip() + '\n' + SERVICE_REST)

# The imports a block leaves out to stay readable.
IMPORTS = {
    'src/core/security/csrf.guard.ts': '''import { Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { env } from "#config/env.js";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
''',
    'src/core/security/permission.guard.ts': '''import { Inject, Injectable, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { PermKey } from "#constants/permissions.js";
import { requireContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { AUTHENTICATED, IS_PUBLIC, REQUIRE_PERMISSION } from "./decorators.js";
import { PERMISSION_SOURCE, type PermissionSource } from "./ports.js";
''',
    'src/core/security/step-up.guard.ts': '''import { Inject, Injectable, Optional, type CanActivate, type ExecutionContext } from "@nestjs/common";
import { Reflector } from "@nestjs/core";
import type { FastifyRequest } from "fastify";
import { requireContext, type RequestContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { AUTHENTICATED, REQUIRE_PERMISSION, type AuthenticatedOptions } from "./decorators.js";
''',
    'src/db/prisma.service.ts': 'const POOL_MAX = { api: 10, worker: 5 } as const;\n',
    'src/modules/comments/comments.mapper.ts': '''import { z } from "zod";
import { publicUserSchema, userMapper } from "#modules/users/users.mapper.js";
export interface CommentWithUser { publicId: string; content: string; replyCount: number; createdAt: Date; user: { id: string; displayName: string } }
''',
    'src/modules/comments/comments.controller.ts': '''import { Controller, Delete, Get, HttpCode, Post } from "@nestjs/common";
import { PERMS } from "#constants/permissions.js";
import { Ctx } from "#core/context/ctx.decorator.js";
import type { RequestContext } from "#core/context/request-context.js";
import { created, paginated } from "#core/http/response.js";
import { Returns } from "#core/http/returns.decorator.js";
import { Idempotent } from "#core/interceptors/decorators.js";
import { RequirePermission } from "#core/security/decorators.js";
import { zIdParams, type IdParams } from "#core/validation/rules.js";
import { Validated } from "#core/validation/validated.decorator.js";
import { commentMapper, commentResponseSchema } from "./comments.mapper.js";
import { createCommentSchema, listCommentsSchema, type CreateCommentInput, type ListCommentsQuery } from "./comments.schema.js";
import { CommentsService } from "./comments.service.js";
''',
    'src/modules/comments/comments.service.ts': '''import { Injectable } from "@nestjs/common";
import type { RequestContext } from "#core/context/request-context.js";
import { Errors } from "#core/errors/index.js";
import { timeAsync } from "#core/logging/index.js";
import { PrismaService, withTx } from "#db/index.js";
import { OutboxService } from "../../events/outbox.service.js";
import { cache } from "#infra/cache/index.js";
import { ContactService } from "#modules/contacts/contact.service.js";
import { CommentsRepository } from "./comments.repository.js";
import type { CreateCommentInput, ListCommentsQuery } from "./comments.schema.js";
''',
    'src/modules/comments/comments.module.ts': '''import { Module } from "@nestjs/common";
import { OutboxService } from "../../events/outbox.service.js";
import { ContactModule } from "#modules/contacts/contact.module.js";
import { CommentsController } from "./comments.controller.js";
import { CommentsRepository } from "./comments.repository.js";
import { CommentsService } from "./comments.service.js";
''',
}
security = os.path.join(lab, 'src/core/security')
guards = [('auth.guard', 'AuthGuard'), ('csrf.guard', 'CsrfGuard'), ('permission.guard', 'PermissionGuard'), ('rate-limit.guard', 'RateLimitGuard'), ('reauth.guard', 'ReauthGuard'), ('step-up.guard', 'StepUpGuard')]
IMPORTS['src/core/security/guard-chain.ts'] = ''.join(f'import {{ {c} }} from "./{m}.js";\n' for m, c in guards if os.path.exists(os.path.join(security, m + '.ts')))
if os.path.exists(os.path.join(security, 'cookies.ts')):
    IMPORTS['src/core/security/csrf.guard.ts'] += 'import { SESSION_COOKIE } from "./cookies.js";\n'
for rel, head in IMPORTS.items():
    edit(rel, lambda t, h=head: h + t)
