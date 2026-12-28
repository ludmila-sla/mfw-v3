import createClient, { type ClientOptions, type Middleware } from "openapi-fetch";
import type { components, paths } from "./generated/core.ts";
import type { components as eventComponents } from "./generated/events.ts";
import type { components as financialComponents, paths as financialPaths } from "./generated/financial.ts";

export type { components, paths };
export type Schemas = components["schemas"];
export type ErrorCode = Schemas["ErrorCode"];
export type EventEnvelope = eventComponents["schemas"]["EventEnvelope"];

const errorCodes: Record<ErrorCode, true> = {
  validation_failed: true,
  unauthenticated: true,
  forbidden: true,
  not_found: true,
  conflict: true,
  rate_limited: true,
  internal: true,
};

const normalizeErrors: Middleware = {
  async onResponse({ response }) {
    if (response.ok) return;
    const body = await response.clone().json().catch(() => null);
    if (body && Object.hasOwn(errorCodes, body.code)) return;
    const error: Schemas["Error"] = {
      code: "internal",
      message: `Resposta fora do contrato (HTTP ${response.status})`,
      requestId: typeof body?.requestId === "string" ? body.requestId : "",
    };
    return Response.json(error, { status: response.status });
  },
};

export const createCoreClient = (options: ClientOptions & { baseUrl: string }) => {
  const client = createClient<paths>(options);
  client.use(normalizeErrors);
  return client;
};

export type FinancialSchemas = financialComponents["schemas"];

export const createFinancialClient = (options: ClientOptions & { baseUrl: string }) =>
  createClient<financialPaths>(options);
