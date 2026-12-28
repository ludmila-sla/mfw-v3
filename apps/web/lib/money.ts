export const money = (cents: number) => (cents / 100).toLocaleString("pt-BR", { style: "currency", currency: "BRL" });

export function cents(value: string): number | undefined {
  const match = value.trim().match(/^(\d{1,3}(?:\.\d{3})+|\d{1,9})(?:,(\d{1,2}))?$/);
  return match ? Number(match[1].replaceAll(".", "")) * 100 + Number((match[2] ?? "").padEnd(2, "0")) : undefined;
}
