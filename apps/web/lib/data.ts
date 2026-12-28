export type Block = { id: string; text: string };
export type Chapter = { id: string; title: string; minutes: number; blocks: Block[] };
export type Book = {
  slug: string;
  title: string;
  author: string;
  category: string;
  tags: string[];
  synopsis: string;
  rating: number;
  age: "Livre" | "12+" | "14+" | "16+" | "18+";
  warnings: string[];
  colors: [string, string];
  chapters: Chapter[];
};
export type Author = { username: string; name: string; bio: string; followers: number; following: number };

export const authors: Author[] = [
  { username: "helena.vaz", name: "Helena Vaz", bio: "Escrevo fantasia com cheiro de chuva e mapas desenhados à mão.", followers: 1284, following: 97 },
  { username: "caio.meireles", name: "Caio Meireles", bio: "Ficção científica sobre gente comum em órbitas estranhas.", followers: 862, following: 143 },
  { username: "nina.albuquerque", name: "Nina Albuquerque", bio: "Romances, cartas não enviadas e cafés que esfriam.", followers: 2310, following: 58 },
  { username: "leo.prado", name: "Leo Prado", bio: "Só leio. Por enquanto.", followers: 12, following: 41 },
];

const paragraphs = [
  "A cidade acordou sem sinos. Pela primeira vez em trezentos anos, a torre permaneceu muda, e o silêncio desceu pelas ladeiras como uma névoa espessa.",
  "Ninguém quis ser o primeiro a perguntar o que havia acontecido. As padeiras acenderam os fornos, os barqueiros soltaram as cordas, e todos fingiram que o dia era igual aos outros.",
  "Foi a menina do porto quem subiu os duzentos degraus. Levava no bolso uma chave que não abria porta alguma e, na outra mão, um pedaço de pão ainda quente.",
  "Lá em cima, encontrou o sino inteiro, sem uma rachadura, e a corda cortada com precisão. No chão, escrito com cera de vela, havia um único nome.",
  "Ela leu o nome duas vezes. Depois apagou tudo com a sola do sapato, porque certas respostas precisam esperar até que alguém esteja pronto para ouvi-las.",
  "Quando desceu, o sol já tocava a água. A cidade olhou para ela como quem olha para uma carta fechada.",
];

function chapters(prefix: string, titles: string[]): Chapter[] {
  return titles.map((title, c) => ({
    id: String(c + 1),
    title,
    minutes: 6 + c * 2,
    blocks: Array.from({ length: 14 }, (_, i) => ({
      id: `${prefix}-${c + 1}-${i + 1}`,
      text: paragraphs[(i + c) % paragraphs.length],
    })),
  }));
}

export const books: Book[] = [
  {
    slug: "a-torre-sem-sinos", title: "A torre sem sinos", author: "helena.vaz", category: "Fantasia",
    tags: ["mistério", "cidade antiga"], rating: 4.8, age: "12+", warnings: [], colors: ["#4c1d95", "#c026d3"],
    synopsis: "Quando o sino que marca o tempo de uma cidade inteira se cala, uma menina do porto decide descobrir quem cortou a corda.",
    chapters: chapters("torre", ["O silêncio", "A chave", "Cera de vela"]),
  },
  {
    slug: "orbita-baixa", title: "Órbita baixa", author: "caio.meireles", category: "Ficção científica",
    tags: ["espaço", "família"], rating: 4.5, age: "14+", warnings: ["Luto"], colors: ["#111827", "#585be0"],
    synopsis: "Uma técnica de manutenção recebe mensagens da irmã vindas de uma estação desativada há onze anos.",
    chapters: chapters("orbita", ["Sinal", "Manutenção", "Janela de retorno"]),
  },
  {
    slug: "cartas-para-depois", title: "Cartas para depois", author: "nina.albuquerque", category: "Romance",
    tags: ["cartas", "recomeço"], rating: 4.7, age: "Livre", warnings: [], colors: ["#831843", "#8b3fd9"],
    synopsis: "Duas pessoas dividem a mesma caixa postal por engano e passam um ano respondendo cartas que não eram para elas.",
    chapters: chapters("cartas", ["Caixa 47", "Resposta", "O endereço certo"]),
  },
  {
    slug: "o-ultimo-turno", title: "O último turno", author: "caio.meireles", category: "Suspense",
    tags: ["noite", "investigação"], rating: 4.2, age: "18+", warnings: ["Violência", "Linguagem forte"], colors: ["#0f0f12", "#7f1d5f"],
    synopsis: "Um vigia noturno percebe que as câmeras do prédio mostram sempre cinco minutos no futuro.",
    chapters: chapters("turno", ["22h55", "Câmera 3"]),
  },
  {
    slug: "atlas-das-chuvas", title: "Atlas das chuvas", author: "helena.vaz", category: "Fantasia",
    tags: ["mapas", "viagem"], rating: 4.6, age: "Livre", warnings: [], colors: ["#164e63", "#7c3aed"],
    synopsis: "Uma cartógrafa precisa mapear onde a chuva nasce antes que a última nuvem desapareça.",
    chapters: chapters("atlas", ["Primeira gota", "Vale seco"]),
  },
  {
    slug: "cafe-frio", title: "Café frio", author: "nina.albuquerque", category: "Contos",
    tags: ["cotidiano"], rating: 4.0, age: "16+", warnings: ["Ansiedade"], colors: ["#3f2a56", "#7451b5"],
    synopsis: "Pequenas histórias sobre conversas que ficaram pela metade.",
    chapters: chapters("cafe", ["Mesa do canto", "Açúcar"]),
  },
];

export const lists = [
  { name: "Para ler nas férias", public: true, books: ["atlas-das-chuvas", "cartas-para-depois", "a-torre-sem-sinos"] },
  { name: "Noites em claro", public: false, books: ["o-ultimo-turno", "orbita-baixa"] },
  { name: "Quero reler", public: false, books: [] },
];

export const reading = [
  { slug: "a-torre-sem-sinos", chapter: "2", percent: 46 },
  { slug: "orbita-baixa", chapter: "1", percent: 12 },
];

export const findBook = (slug: string) => books.find((b) => b.slug === slug);
export const findAuthor = (username: string) => authors.find((a) => a.username === username);
export const authorName = (username: string) => findAuthor(username)?.name ?? username;
