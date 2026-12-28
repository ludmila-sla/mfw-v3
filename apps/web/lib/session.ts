import { cookies, headers } from "next/headers";
import { createCoreClient, createFinancialClient, type Schemas } from "@mfw/contracts";

export const SESSION_COOKIE = "mfw_session";

async function sessionOptions() {
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  const forwarded = (await headers()).get("x-forwarded-for");
  return {
    cache: "no-store" as const,
    headers: {
      ...(token && { authorization: `Bearer ${token}` }),
      ...(forwarded && { "x-forwarded-for": forwarded }),
    },
  };
}

export async function core() {
  return createCoreClient({ baseUrl: process.env.MFW_CORE_URL ?? "http://127.0.0.1:8080/v1", ...(await sessionOptions()) });
}

export async function financial() {
  return createFinancialClient({ baseUrl: process.env.MFW_FINANCIAL_URL ?? "http://127.0.0.1:8081/v1", ...(await sessionOptions()) });
}

export async function currentAccount(): Promise<{ account?: Schemas["Account"]; unavailable?: boolean }> {
  if (!(await cookies()).has(SESSION_COOKIE)) return {};
  try {
    const { data, response } = await (await core()).GET("/me");
    if (data) return { account: data };
    return response.status === 401 ? {} : { unavailable: true };
  } catch {
    return { unavailable: true };
  }
}
