"use client";

import Link from "next/link";
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from "react";
import { themeLabels, themeNames } from "@mfw/design-tokens";
import type { Schemas } from "@mfw/contracts";
import { saveProgress, setBookmark } from "@/app/(site)/biblioteca/actions";
import { Comments } from "@/components/Comments";
import { defaultPrefs, limits, parsePrefs, type ReaderPrefs } from "@/lib/reader-prefs";
import { addToHistory, HISTORY_KEY, parseHistory } from "@/lib/shelf";
import { readStored, writeStored } from "@/lib/storage";
import { useReadingTime } from "@/lib/use-reading-time";

const PREFS_KEY = "mfw:reader";
const families = { serif: "var(--font-reading), serif", sans: "var(--font-ui), sans-serif", mono: "ui-monospace, monospace" };
const sliders = [
  { key: "size", label: "Tamanho da fonte", step: 1 },
  { key: "leading", label: "Espaçamento entre linhas", step: 0.1 },
  { key: "margin", label: "Margens", step: 4 },
  { key: "width", label: "Largura do texto", step: 20 },
] as const;

type ChapterRef = { id: string; title: string; blockIds: string[] };
type Member = {
  position?: { chapterId: string; blockId: string; readAt: number };
  marks: { chapterId: string; blockId: string }[];
};
type Props = { slug: string; title: string; chapter: Schemas["Chapter"]; chapters: ChapterRef[]; member?: Member; ad?: React.ReactNode };

export function Reader({ slug, title, chapter, chapters, member, ad }: Props) {
  const [prefs, setPrefs] = useState<ReaderPrefs>(defaultPrefs);
  const [panel, setPanel] = useState<"toc" | "prefs" | null>(null);
  const [percent, setPercent] = useState(0);
  const [marks, setMarks] = useState<string[]>([]);
  const [ready, setReady] = useState(false);
  const [notice, setNotice] = useState("");
  const [talk, setTalk] = useState<string>();
  const [counts, setCounts] = useState<Record<string, number>>({});
  const [version, setVersion] = useState(0);
  const blockIds = chapter.blocks.map((block) => block.id);
  const wholeChapter = useCallback((page?: Schemas["CommentPage"]) => {
    if (page) setCounts(page.blockCounts);
  }, []);
  const oneParagraph = useCallback((page?: Schemas["CommentPage"]) => {
    if (page) setVersion((value) => value + 1);
  }, []);
  const index = chapters.findIndex((c) => c.id === chapter.id);
  const number = index + 1;
  const current = useRef(chapter.blocks[0]?.id ?? "");
  const positionKey = `mfw:position:${slug}:${chapter.id}`;
  const marksKey = `mfw:marks:${slug}`;
  const readAtKey = `mfw:read-at:${slug}:${chapter.id}`;
  const synced = useRef(member);
  const sync = useRef(0);
  const report = useRef((delay: number) => {
    if (!synced.current) return;
    window.clearTimeout(sync.current);
    sync.current = window.setTimeout(() => {
      const max = document.documentElement.scrollHeight - window.innerHeight;
      const read = max > 0 ? Math.min(100, Math.max(0, Math.round((window.scrollY / max) * 100))) : 100;
      saveProgress(slug, { chapterId: chapter.id, blockId: current.current, percent: read, readAt: new Date().toISOString() })
        .then((done) => { if (!done) setNotice("Progresso não sincronizado"); })
        .catch(() => setNotice("Progresso não sincronizado"));
    }, delay);
  });

  useReadingTime(slug, chapter.id, Boolean(member), () => setNotice("A leitura continuou em outro aparelho ou aba"));

  useEffect(() => {
    setPrefs(parsePrefs(readStored(PREFS_KEY)));
    const linked = window.location.hash.slice(1);
    if (chapter.blocks.some((b) => b.id === linked)) {
      writeStored(positionKey, linked);
      window.history.replaceState(window.history.state, "", window.location.pathname);
    }
    const remote = synced.current?.position;
    const newer = !linked && remote?.chapterId === chapter.id && remote.readAt > Number(readStored(readAtKey) ?? 0);
    const saved = newer ? remote.blockId : readStored(positionKey);
    if (typeof saved === "string" && chapter.blocks.some((b) => b.id === saved)) current.current = saved;
    const savedMarks = synced.current ? synced.current.marks.map((mark) => mark.blockId) : readStored(marksKey);
    setMarks(Array.isArray(savedMarks) ? savedMarks.filter((m) => typeof m === "string") : []);
    writeStored(HISTORY_KEY, addToHistory(parseHistory(readStored(HISTORY_KEY)), { slug, chapter: chapter.id, number, at: Date.now() }));
    setReady(true);
    report.current(1000);
    return () => window.clearTimeout(sync.current);
  }, [slug, chapter, number, positionKey, marksKey, readAtKey]);

  useLayoutEffect(() => {
    if (!ready) return;
    if (current.current === chapter.blocks[0]?.id) window.scrollTo(0, 0);
    else document.getElementById(current.current)?.scrollIntoView();
  }, [ready, prefs, chapter]);

  useEffect(() => {
    if (!ready) return;
    let frame = 0;
    const track = () => {
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const block = chapter.blocks.find((b) => (document.getElementById(b.id)?.getBoundingClientRect().bottom ?? 0) > 96);
        if (block) {
          current.current = block.id;
          writeStored(positionKey, block.id);
          writeStored(readAtKey, Date.now());
          report.current(2000);
        }
        const max = document.documentElement.scrollHeight - window.innerHeight;
        setPercent(max > 0 ? Math.round((window.scrollY / max) * 100) : 100);
      });
    };
    window.addEventListener("scroll", track, { passive: true });
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("scroll", track);
    };
  }, [ready, chapter, positionKey, readAtKey]);

  const update = (patch: Partial<ReaderPrefs>) => {
    const next = parsePrefs({ ...prefs, ...patch });
    setPrefs(next);
    writeStored(PREFS_KEY, next);
  };

  const toggleMark = async () => {
    const id = current.current;
    const next = marks.includes(id) ? marks.filter((m) => m !== id) : [...marks, id];
    if (member) {
      const owner = member.marks.find((mark) => mark.blockId === id)?.chapterId ?? chapter.id;
      if (!(await setBookmark(slug, owner, id, next.includes(id)))) return setNotice("Não foi possível salvar o marcador");
    } else writeStored(marksKey, next);
    setMarks(next);
    setNotice(next.includes(id) ? "Marcador adicionado" : "Marcador removido");
  };

  const found = marks.flatMap((id) => {
    const owner = chapters.find((c) => c.blockIds.includes(id));
    return owner ? [{ id, chapterId: owner.id, chapter: chapters.indexOf(owner) + 1, paragraph: owner.blockIds.indexOf(id) + 1 }] : [];
  });
  const previous = chapters[index - 1];
  const next = chapters[index + 1];

  return (
    <div className="reader" data-theme={prefs.theme === "site" ? undefined : prefs.theme}>
      <header className="reader-bar">
        <div className="container">
          <Link className="btn btn-small" href={`/livro/${slug}`}>Voltar</Link>
          <strong className="reader-title">{title}</strong>
          <div className="row" style={{ flexWrap: "nowrap", gap: ".35rem" }}>
            <button type="button" className="btn btn-small" onClick={toggleMark}>Marcar</button>
            <button type="button" className="btn btn-small" aria-expanded={panel === "toc"} onClick={() => setPanel(panel === "toc" ? null : "toc")}>Índice</button>
            <button type="button" className="btn btn-small" aria-expanded={panel === "prefs"} aria-label="Ajustes de leitura" onClick={() => setPanel(panel === "prefs" ? null : "prefs")}>Aa</button>
          </div>
        </div>
      </header>

      {panel === "toc" && (
        <nav className="panel card" aria-label="Índice">
          <ol className="toc">
            {chapters.map((c, i) => (
              <li key={c.id}>
                <Link href={`/ler/${slug}/${c.id}`} aria-current={c.id === chapter.id ? "page" : undefined} onClick={() => setPanel(null)}>
                  {i + 1}. {c.title}
                </Link>
              </li>
            ))}
          </ol>
          <h3>Marcadores</h3>
          {found.length === 0 && <p className="muted">Nenhum marcador ainda.</p>}
          {found.map(({ id, chapterId, chapter: owner, paragraph }) => {
            const label = `Capítulo ${owner}, parágrafo ${paragraph}`;
            return chapterId === chapter.id ? (
              <button key={id} type="button" className="mark link" onClick={() => { current.current = id; writeStored(positionKey, id); setPanel(null); document.getElementById(id)?.scrollIntoView(); }}>
                {label}
              </button>
            ) : (
              <Link key={id} className="mark link" href={`/ler/${slug}/${chapterId}#${id}`} onClick={() => setPanel(null)}>
                {label}
              </Link>
            );
          })}
        </nav>
      )}

      {panel === "prefs" && (
        <section className="panel card" aria-label="Ajustes de leitura">
          {sliders.map(({ key, label, step }) => (
            <label key={key} className="field">
              {label}
              <input type="range" min={limits[key][0]} max={limits[key][1]} step={step} value={prefs[key]} onChange={(e) => update({ [key]: Number(e.target.value) })} />
            </label>
          ))}
          <label className="field">
            Família tipográfica
            <select className="input" value={prefs.family} onChange={(e) => update({ family: e.target.value as ReaderPrefs["family"] })}>
              <option value="serif">Serifada</option>
              <option value="sans">Sem serifa</option>
              <option value="mono">Monoespaçada</option>
            </select>
          </label>
          <label className="field">
            Tema do leitor
            <select className="input" value={prefs.theme} onChange={(e) => update({ theme: e.target.value as ReaderPrefs["theme"] })}>
              <option value="site">Igual ao site</option>
              {themeNames.map((name) => <option key={name} value={name}>{themeLabels[name]}</option>)}
            </select>
          </label>
        </section>
      )}

      <main className="page" style={{ maxWidth: prefs.width, paddingInline: prefs.margin, fontFamily: families[prefs.family], fontSize: prefs.size, lineHeight: prefs.leading }}>
        <p className="muted">Capítulo {number}</p>
        <p className="toast" role="status">{notice}</p>
        <h1>{chapter.title}</h1>
        {chapter.blocks.map((block, i) => (
          <p key={block.id} id={block.id}>
            {block.text}
            <button
              type="button"
              className="comment-mark"
              aria-label={`Comentários do parágrafo ${i + 1}: ${counts[block.id] ?? 0}`}
              onClick={() => { setPanel(null); setTalk(block.id); }}
            >
              {counts[block.id] ?? "+"}
            </button>
          </p>
        ))}
        {ad}
        <div className="row" style={{ justifyContent: "space-between" }}>
          {previous ? <Link className="btn" href={`/ler/${slug}/${previous.id}`}>Capítulo anterior</Link> : <span />}
          {next ? <Link className="btn btn-primary" href={`/ler/${slug}/${next.id}`}>Próximo capítulo</Link> : <Link className="btn" href={`/livro/${slug}`}>Fim da obra</Link>}
        </div>
        <section className="chapter-comments" aria-label="Comentários do capítulo">
          <h2>Comentários</h2>
          <Comments slug={slug} chapterId={chapter.id} blockIds={blockIds} member={Boolean(member)} version={version} onChange={wholeChapter} />
        </section>
      </main>
      {talk && (
        <aside className="panel card" aria-label="Comentários do parágrafo">
          <div className="row" style={{ justifyContent: "space-between" }}>
            <strong>Parágrafo {blockIds.indexOf(talk) + 1}</strong>
            <button type="button" className="btn btn-small" onClick={() => setTalk(undefined)}>Fechar</button>
          </div>
          <Comments key={talk} slug={slug} chapterId={chapter.id} blockIds={blockIds} block={talk} member={Boolean(member)} version={0} onChange={oneParagraph} />
        </aside>
      )}
      <div className="progress reader-progress" role="progressbar" aria-label="Progresso do capítulo" aria-valuenow={percent} aria-valuemin={0} aria-valuemax={100}>
        <i style={{ width: `${percent}%` }} />
      </div>
    </div>
  );
}
