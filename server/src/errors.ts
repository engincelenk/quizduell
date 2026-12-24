import type { ContentfulStatusCode } from "hono/utils/http-status";

/** Erwarteter Fehler mit einem Kürzel, das die App in einen Text übersetzt. */
export class ApiError extends Error {
  readonly status: ContentfulStatusCode;
  readonly code: string;

  constructor(status: ContentfulStatusCode, code: string) {
    super(code);
    this.status = status;
    this.code = code;
  }
}
