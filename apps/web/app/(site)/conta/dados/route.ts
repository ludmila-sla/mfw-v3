import { core, financial } from "@/lib/session";

const failure = (status: number) => new Response("Não foi possível exportar os dados.", { status });

export async function GET() {
  const [platform, money] = [await core(), await financial()];
  try {
    const account = await platform.GET("/me/export");
    if (!account.data) return failure(account.response.status);
    const finance = await money.GET("/export");
    if (!finance.data) return failure(finance.response.status);
    return Response.json(
      { ...account.data, financial: finance.data },
      { headers: { "content-disposition": 'attachment; filename="mfw-meus-dados.json"', "cache-control": "no-store" } },
    );
  } catch {
    return failure(503);
  }
}
