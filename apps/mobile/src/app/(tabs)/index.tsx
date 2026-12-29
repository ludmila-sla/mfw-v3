import type { Schemas } from "@mfw/contracts";
import { router } from "expo-router";
import { useState } from "react";
import { useAccount } from "../../lib/account";
import { api } from "../../lib/api";
import { Button, Card, Field, Label, Loading, Screen } from "../../ui/kit";
import { useLoad } from "../../ui/use-load";

const open = (slug: string) => router.push({ pathname: "/livro/[slug]", params: { slug } });

export default function Discover() {
  const { state } = useAccount();
  const member = state.status === "signedIn" && state.account.status === "active";
  const [text, setText] = useState("");
  const [query, setQuery] = useState("");
  const books = useLoad(() => api.GET("/books", { params: { query: { q: query || undefined } } }), [query, state.status]);
  const reading = useLoad(async () => (member ? api.GET("/me/progress", { params: { query: { limit: 3 } } }) : { data: undefined }), [member]);

  return (
    <Screen>
      <Field label="Buscar" maxLength={100} returnKeyType="search" value={text} onChangeText={setText} onSubmitEditing={() => setQuery(text.trim())} />
      {reading.data && reading.data.items.length > 0 && (
        <>
          <Label title>Continue lendo</Label>
          {reading.data.items.map((item) => (
            <Card key={item.book.slug} label={item.book.title} onPress={() => open(item.book.slug)}>
              <Label>{item.book.title}</Label>
              <Label muted>{`Capítulo ${item.chapterNumber ?? "?"}, ${item.percent}%`}</Label>
            </Card>
          ))}
        </>
      )}
      <Label title>{query ? "Resultados" : "Descobrir"}</Label>
      {!books.data && !books.error && <Loading />}
      {books.error && (
        <>
          <Label>{books.error}</Label>
          <Button label="Tentar de novo" onPress={books.retry} />
        </>
      )}
      {books.data?.items.length === 0 && <Label muted>Nenhum livro encontrado.</Label>}
      {books.data?.items.map((book: Schemas["BookSummary"]) => (
        <Card key={book.slug} label={book.title} onPress={() => open(book.slug)}>
          <Label>{book.title}</Label>
          <Label muted>{`${book.author.name}, ${book.category}`}</Label>
        </Card>
      ))}
    </Screen>
  );
}
