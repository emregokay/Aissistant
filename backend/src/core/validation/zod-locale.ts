// The FIRST import of src/main.ts, before #config/env.js (whose schema parses at import time).
// Issue MESSAGES come in tr-TR; field paths stay machine keys. Custom messages in schemas are in
// that language too; a per-parse `error` map is never passed: it would override this. Several locales: architecture/nestjs-mapping.md.
import { z } from "zod";

z.config(z.locales.tr());
