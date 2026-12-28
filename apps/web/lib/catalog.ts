type Searchable = { title: string; category: string; tags: string[]; author: string };

export const normalize = (text: string) =>
  text.normalize("NFD").replace(/\p{Diacritic}/gu, "").toLocaleLowerCase("pt-BR").trim();

export function filterBooks<T extends Searchable>(list: T[], query: string, category: string | null): T[] {
  const q = normalize(query);
  return list.filter(
    (book) =>
      (!category || book.category === category) &&
      (!q || normalize([book.title, book.author.replace(".", " "), ...book.tags].join(" ")).includes(q)),
  );
}
