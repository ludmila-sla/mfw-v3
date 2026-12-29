import { expect, test } from "@playwright/test";

const pages = ["/", "/descobrir", "/livro/a-torre-sem-sinos", "/ler/a-torre-sem-sinos/1", "/perfil/helena.vaz", "/biblioteca", "/novidades", "/estudio", "/estudio/a-torre-sem-sinos", "/design", "/entrar"];

for (const width of [360, 768, 1440]) {
  test(`sem rolagem horizontal nem erros em ${width}px`, async ({ page }, info) => {
    const errors: string[] = [];
    page.on("pageerror", (error) => errors.push(error.message));
    page.on("console", (message) => message.type() === "error" && errors.push(message.text()));
    // O AdSense real devolve 400 para o cliente de teste; o script vazio mantém o teste sem rede externa.
    await page.route("**/pagead2.googlesyndication.com/**", (route) => route.fulfill({ contentType: "text/javascript", headers: { "access-control-allow-origin": "*" }, body: "" }));
    await page.setViewportSize({ width, height: 800 });
    for (const path of pages) {
      await page.goto(path);
      const overflow = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
      expect(overflow, path).toBeLessThanOrEqual(0);
      await page.screenshot({ path: info.outputPath(`${path.replaceAll("/", "_") || "home"}.png`) });
    }
    expect(errors).toEqual([]);
  });
}

test("navegação e rota inexistente", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("navigation", { name: "Principal", exact: true }).getByRole("link", { name: "Descobrir" }).click();
  await expect(page.getByRole("heading", { name: "Descobrir" })).toBeVisible();
  await page.getByRole("searchbox").fill("orbita");
  await expect(page.getByRole("status")).toHaveText("1 obra");
  const response = await page.goto("/livro/nao-existe");
  expect(response?.status()).toBe(404);
});

test("leitor mantém preferências e posição", async ({ page }) => {
  await page.goto("/ler/a-torre-sem-sinos/1");
  const target = page.locator("#torre-1-8");
  await target.evaluate((el) => el.scrollIntoView());
  await expect.poll(() => page.evaluate(() => localStorage.getItem("mfw:position:a-torre-sem-sinos:1"))).toContain("torre-1-8");
  await page.getByRole("button", { name: "Ajustes de leitura" }).click();
  await page.getByLabel("Tamanho da fonte").fill("26");
  await expect.poll(async () => Math.abs((await target.boundingBox())!.y)).toBeLessThan(120);
  await page.reload();
  await expect(page.locator(".page")).toHaveCSS("font-size", "26px");
  await expect.poll(async () => Math.abs((await target.boundingBox())!.y)).toBeLessThan(120);
});

test("rascunho do estúdio sobrevive ao recarregar", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-draft-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/estudio/a-torre-sem-sinos");
  await page.getByRole("button", { name: "Novo capítulo", exact: true }).click();
  await expect(page.getByRole("button", { name: "Publicar capítulo" })).toBeDisabled();
  await page.getByLabel("Parágrafo 1", { exact: true }).fill("Era uma vez.");
  await page.reload();
  await page.getByRole("button", { name: "Novo capítulo", exact: true }).first().click();
  await expect(page.getByLabel("Parágrafo 1", { exact: true })).toHaveValue("Era uma vez.");
});

test("estúdio exige conta ativa", async ({ page }) => {
  await page.goto("/estudio/a-torre-sem-sinos");
  await expect(page).toHaveURL(/\/estudio$/);
  await expect(page.getByText("Entre e conclua o cadastro para escrever.")).toBeVisible();
});

test("marcador de outro capítulo abre no parágrafo marcado", async ({ page }) => {
  await page.goto("/ler/a-torre-sem-sinos/1");
  await page.evaluate(() => {
    localStorage.setItem("mfw:marks:a-torre-sem-sinos", JSON.stringify(["torre-2-9"]));
    localStorage.setItem("mfw:position:a-torre-sem-sinos:2", JSON.stringify("torre-2-2"));
  });
  await page.reload();
  await page.getByRole("button", { name: "Índice" }).click();
  await page.getByRole("link", { name: "Capítulo 2, parágrafo 9" }).click();
  await page.waitForURL(/\/2#torre-2-9$/);
  await expect.poll(async () => Math.abs((await page.locator("#torre-2-9").boundingBox())!.y)).toBeLessThan(120);
  await page.waitForTimeout(300);
  expect(Math.abs((await page.locator("#torre-2-9").boundingBox())!.y)).toBeLessThan(120);
});

test("logo do início não é esticada", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 });
  await page.goto("/");
  const box = (await page.locator(".hero-logo img").boundingBox())!;
  expect(Math.abs(box.width - box.height)).toBeLessThan(2);
});

test("perfil e biblioteca mostram estados vazios", async ({ page }) => {
  await page.goto("/perfil/leo.prado");
  await expect(page.getByText("Nenhuma obra publicada.")).toBeVisible();
  await page.goto("/biblioteca");
  await expect(page.getByText("Nenhum favorito ainda.")).toBeVisible();
});

test("posição lida depois do marcador sobrevive ao recarregar", async ({ page }) => {
  await page.goto("/ler/a-torre-sem-sinos/1#torre-1-3");
  await expect(page).toHaveURL(/\/1$/);
  await page.locator("#torre-1-8").evaluate((el) => el.scrollIntoView());
  const position = () => page.evaluate(() => localStorage.getItem("mfw:position:a-torre-sem-sinos:1"));
  await expect.poll(position).toContain("torre-1-8");
  await page.reload();
  await expect.poll(async () => Math.abs((await page.locator("#torre-1-8").boundingBox())!.y)).toBeLessThan(120);
  expect(await position()).toContain("torre-1-8");
});

test("falha ao gravar o rascunho é avisada", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-full-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.addInitScript(() => {
    Storage.prototype.setItem = () => {
      throw new DOMException("cheio", "QuotaExceededError");
    };
  });
  await page.goto("/estudio/a-torre-sem-sinos");
  await page.getByLabel("Título do capítulo").fill("Outro");
  await expect(page.getByText("Não foi possível salvar o rascunho")).toBeVisible();
});

test("marcador inválido é ignorado", async ({ page }) => {
  await page.goto("/ler/a-torre-sem-sinos/1");
  await page.evaluate(() => localStorage.setItem("mfw:marks:a-torre-sem-sinos", JSON.stringify(["xyz"])));
  await page.reload();
  await page.getByRole("button", { name: "Índice" }).click();
  await expect(page.getByText("Nenhum marcador ainda.")).toBeVisible();
});

test("favoritos e histórico aparecem na biblioteca", async ({ page }) => {
  await page.goto("/biblioteca");
  await expect(page.getByText("Nenhum favorito ainda.")).toBeVisible();
  await expect(page.getByText("Nenhuma leitura registrada.")).toBeVisible();
  await page.goto("/livro/orbita-baixa");
  await page.getByRole("button", { name: "☆ Favoritar" }).click();
  await page.goto("/ler/orbita-baixa/2");
  await expect(page.getByRole("heading", { name: "Manutenção" })).toBeVisible();
  await page.goto("/biblioteca");
  await expect(page.getByRole("link", { name: /Órbita baixa, capítulo 2/ })).toBeVisible();
  await expect(page.getByText("Nenhum favorito ainda.")).toHaveCount(0);
});

test("tema escolhido persiste", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("combobox", { name: "Tema" }).selectOption("sepia");
  await page.reload();
  await expect(page.locator("html")).toHaveAttribute("data-theme", "sepia");
});

test("título longo sem espaços não estoura a página", async ({ page }) => {
  await page.setViewportSize({ width: 360, height: 800 });
  await page.goto("/livro/a-torre-sem-sinos");
  await page.locator("h1").evaluate((el) => (el.textContent = "x".repeat(81)));
  expect(await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth)).toBeLessThanOrEqual(0);
});

test("verifica celular, conclui cadastro e sai", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `e2e-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/entrar");
  await page.getByRole("textbox", { name: "Celular" }).fill("+55 11 99999-9999");
  await page.getByRole("button", { name: "Enviar código" }).click();
  await page.getByLabel("Código de 6 dígitos").fill("000000");
  await page.getByRole("button", { name: "Verificar" }).click();
  await expect(page.getByText("Código inválido ou expirado")).toBeVisible();
  await page.getByLabel("Código de 6 dígitos").fill("123456");
  await page.getByRole("button", { name: "Verificar" }).click();
  await page.getByLabel("Nome", { exact: true }).fill("Ana Lima");
  await page.getByLabel("Nome de usuário").fill("ana.lima");
  await page.getByLabel("Data de nascimento").fill("2000-01-02");
  await page.getByRole("button", { name: "Concluir cadastro" }).click();
  await expect(page.getByText("@ana.lima")).toBeVisible();
  await page.getByRole("button", { name: "Sair" }).click();
  await expect(page.getByText("ainda não está configurado")).toBeVisible();
});

test("campo do código sobrevive a reenvio recusado e a recarregar", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `e2e-resend-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/entrar");
  const phone = page.getByRole("textbox", { name: "Celular" });
  const code = page.getByLabel("Código de 6 dígitos");
  await phone.fill("+5511999999999");
  await page.getByRole("button", { name: "Enviar código" }).click();
  await expect(code).toBeVisible();
  await phone.fill("+5511999990000");
  await page.getByRole("button", { name: "Reenviar código" }).click();
  await expect(page.getByText("Muitas tentativas")).toBeVisible();
  await expect(code).toBeVisible();
  await page.reload();
  await page.getByRole("button", { name: "Já tenho um código" }).click();
  await expect(code).toBeVisible();
});

test("conta ativa guarda favorito e lista no servidor", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-library-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/biblioteca");
  await page.getByLabel("Nome da nova lista").fill("Ler depois");
  await page.getByRole("button", { name: "Criar lista" }).click();
  await expect(page.getByRole("link", { name: "Ler depois" })).toBeVisible();
  await page.goto("/livro/a-torre-sem-sinos");
  await page.getByRole("button", { name: "☆ Favoritar" }).click();
  await expect(page.getByRole("button", { name: "★ Favorito" })).toBeVisible();
  await page.getByLabel("Adicionar a uma lista").selectOption({ label: "Ler depois" });
  await expect(page.getByText("Adicionado à lista")).toBeVisible();
  await page.goto("/biblioteca");
  await expect(page.getByText("1 obra · privada")).toBeVisible();
  await expect(page.getByText("Nenhum favorito ainda.")).toHaveCount(0);
});

test("busca e categoria filtram o catálogo pela URL", async ({ page }) => {
  await page.goto("/descobrir");
  await page.getByRole("searchbox", { name: "Buscar livros" }).fill("TORRE");
  await page.getByRole("button", { name: "Buscar" }).click();
  await expect(page).toHaveURL(/q=TORRE/);
  await expect(page.getByRole("link", { name: /A Torre sem Sinos/i })).toBeVisible();
  await page.getByRole("searchbox", { name: "Buscar livros" }).fill("zzzz");
  await page.getByRole("button", { name: "Buscar" }).click();
  await expect(page.getByText("Nenhuma obra encontrada. Tente outro termo.")).toBeVisible();
});

test("conta ativa segue e bloqueia um autor", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-social-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/");
  await page.getByRole("link", { name: "Caio Meireles", exact: true }).click();
  await page.getByRole("button", { name: "Seguir", exact: true }).click();
  await expect(page.getByRole("button", { name: "Deixar de seguir" })).toBeVisible();
  await page.getByRole("button", { name: "Bloquear", exact: true }).click();
  await expect(page.getByRole("button", { name: "Seguir", exact: true })).toHaveCount(0);
  await page.goto("/conta");
  await page.getByRole("button", { name: "Desbloquear Caio Meireles" }).click();
  await expect(page.getByText("Nenhuma conta bloqueada.")).toBeVisible();
});

test("comentário de parágrafo com spoiler e marcação não executa", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-comment-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  const dialogs: string[] = [];
  page.on("dialog", async (dialog) => {
    dialogs.push(dialog.message());
    await dialog.dismiss();
  });
  await page.goto("/livro/a-torre-sem-sinos");
  await page.getByRole("link", { name: /Ler|Continuar/ }).first().click();
  await page.getByRole("button", { name: /Comentários do parágrafo 1:/ }).click();
  const panel = page.getByRole("complementary", { name: "Comentários do parágrafo" });
  await panel.getByLabel("Seu comentário").fill("<img src=x onerror=alert(1)>");
  await panel.getByLabel("Contém spoiler").check();
  await panel.getByRole("button", { name: "Publicar" }).click();
  await panel.getByText("Spoiler: mostrar").click();
  await expect(panel.getByText("<img src=x onerror=alert(1)>")).toBeVisible();
  await expect(page.getByRole("button", { name: "Comentários do parágrafo 1: 1" })).toBeVisible();
  expect(dialogs).toEqual([]);
});

test("conta ativa vê novidades, lê notificações, escolhe preferências e avalia", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-news-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/novidades");
  await expect(page.getByRole("heading", { name: "Novidades" })).toBeVisible();
  await page.getByRole("link", { name: "Notificações" }).click();
  await expect(page.getByText("1 não lida")).toBeVisible();
  await page.getByRole("button", { name: "Marcar todas como lidas" }).click();
  await expect(page.getByText("0 não lidas")).toBeVisible();
  await page.getByLabel("Curtidas nos comentários").uncheck();
  await page.getByRole("button", { name: "Salvar preferências" }).click();
  await expect(page.getByText("Preferências salvas.")).toBeVisible();
  await expect(page.getByLabel("Curtidas nos comentários")).not.toBeChecked();
  await page.goto("/livro/a-torre-sem-sinos");
  await page.getByRole("button", { name: "Dar nota 4" }).click();
  await expect(page.getByRole("button", { name: "Dar nota 4" })).toHaveAttribute("aria-pressed", "true");
  await page.getByRole("button", { name: "Remover nota" }).click();
  await expect(page.getByRole("button", { name: "Remover nota" })).toHaveCount(0);
});

test("visitante é levado a entrar para ver novidades", async ({ page }) => {
  await page.goto("/novidades");
  await expect(page).toHaveURL(/\/entrar/);
});

test("conta ativa denuncia um perfil e não repete a denúncia", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-report-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/perfil/caio.meireles");
  await page.getByRole("link", { name: "Denunciar perfil" }).click();
  await page.getByLabel("Motivo").selectOption("harassment");
  await page.getByRole("button", { name: "Enviar denúncia" }).click();
  await expect(page.getByRole("status")).toContainText("Denúncia recebida");
  await page.reload();
  await page.getByRole("button", { name: "Enviar denúncia" }).click();
  await expect(page.getByText("Você já denunciou este conteúdo.")).toBeVisible();
});

test("conta adulta liga o conteúdo 18+", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-adult-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/conta");
  await page.getByLabel("Mostrar obras para maiores de 18 anos").check();
  await page.getByRole("button", { name: "Salvar", exact: true }).click();
  await page.reload();
  await expect(page.getByLabel("Mostrar obras para maiores de 18 anos")).toBeChecked();
});

test("administração exige papel e registra a decisão de uma denúncia", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-noadmin-${info.project.name}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/admin");
  await expect(page.getByRole("heading", { name: "Administração" })).toHaveCount(0);
  await context.addCookies([{ name: "mfw_session", value: `admin-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/admin");
  await page.getByLabel("Justificativa").fill("Sem fundamento");
  await page.getByRole("button", { name: "Decidir" }).click();
  await expect(page.getByRole("status")).toContainText("Ação registrada");
  await expect(page.getByText("report.resolved")).toBeVisible();
});

test("autor denunciado se manifesta no processo", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-case-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/notificacoes");
  await page.getByRole("link", { name: "Ver processo" }).click();
  await page.getByLabel("Sua manifestação").fill("Sou o autor");
  await page.getByRole("button", { name: "Enviar manifestação" }).click();
  await expect(page.getByText("Em análise")).toBeVisible();
});

test("leitor avisa quando a leitura continua em outro aparelho", async ({ page, context }) => {
  await context.addCookies([{ name: "mfw_session", value: "author-elsewhere", url: "http://127.0.0.1:3100" }]);
  const opened = page.waitForResponse((response) => response.request().method() === "POST");
  await page.goto("/ler/a-torre-sem-sinos/1");
  await opened;
  await expect(page.getByText("A leitura continuou em outro aparelho ou aba")).toBeVisible();
});

test("autor vê as estatísticas de leitura da obra", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-stats-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/estudio/a-torre-sem-sinos");
  await page.getByText("Estatísticas de leitura").click();
  await expect(page.getByText("2 leitores, 1 h 30 min de leitura.")).toBeVisible();
});

test("administrador vê indicadores e salva configurações", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `admin-settings-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/admin");
  await expect(page.getByText("Leitores em 30 dias")).toBeVisible();
  await expect(page.getByLabel("Anúncio a cada N capítulos")).toHaveValue("3");
  await page.getByRole("button", { name: "Salvar configurações" }).click();
  await expect(page.getByLabel("Anúncio a cada N capítulos")).toHaveValue("3");
});

test("autor vê só o próprio saldo e solicita saque", async ({ page, context }, info) => {
  const session = (name: string) => context.addCookies([{ name: "mfw_session", value: `${name}-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await session("author-rich");
  await page.goto("/ganhos");
  await expect(page.getByText("Disponível: R$ 50,00")).toBeVisible();
  await page.getByLabel("Valor (R$)").fill("12,50");
  await page.getByLabel("Chave PIX").fill("ana@example.com");
  await page.getByRole("button", { name: "Solicitar saque" }).click();
  await expect(page.getByRole("status")).toHaveText("Saque registrado.");
  await expect(page.getByText("R$ 12,50 para ***.com")).toBeVisible();
  await session("author-other");
  await page.goto("/ganhos");
  await expect(page.getByText("Disponível: R$ 0,00")).toBeVisible();
  await expect(page.getByText("Nenhum saque.")).toBeVisible();
});

test("leitor sem assinatura vê o plano", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `author-plan-${info.project.name}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/assinatura");
  await expect(page.getByText("Você não tem assinatura ativa.")).toBeVisible();
  await expect(page.getByRole("button", { name: "Assinar" })).toBeVisible();
});

test("fornecedor de anúncios fora do ar não impede a leitura", async ({ page }) => {
  const errors: string[] = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.route("**/pagead2.googlesyndication.com/**", (route) => route.abort());
  await page.goto("/ler/a-torre-sem-sinos/1");
  await expect(page.getByRole("complementary", { name: "Publicidade" })).toBeVisible();
  await page.getByRole("link", { name: "Próximo capítulo" }).click();
  await expect(page).toHaveURL(/\/ler\/a-torre-sem-sinos\/2$/);
  expect(errors).toEqual([]);
});

test("conta baixa os dados, pede a exclusão e cancela", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `leaving-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/conta");
  const download = page.waitForEvent("download");
  await page.getByRole("link", { name: "Baixar meus dados" }).click();
  const file = await download;
  expect(file.suggestedFilename()).toBe("mfw-meus-dados.json");
  const chunks: Buffer[] = [];
  for await (const chunk of await file.createReadStream()) chunks.push(chunk as Buffer);
  const data = JSON.parse(Buffer.concat(chunks).toString());
  expect(data.account.email).toBe("ana@example.com");
  expect(data.financial.withdrawals).toEqual([]);
  await page.getByLabel("Quero excluir minha conta").check();
  await page.getByRole("button", { name: "Excluir conta" }).click();
  await expect(page.getByText("Sua conta será excluída em 28/01/2027.")).toBeVisible();
  await page.getByRole("button", { name: "Cancelar exclusão" }).click();
  await expect(page.getByRole("button", { name: "Excluir conta" })).toBeVisible();
});

test("conta avisa quando o cancelamento da exclusão falha", async ({ page, context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `leaving-late-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  await page.goto("/conta");
  await page.getByRole("button", { name: "Cancelar exclusão" }).click();
  await expect(page.getByText("Não foi possível cancelar: o prazo já terminou.")).toBeVisible();
});

test("exportação sem o Financial não entrega arquivo parcial", async ({ context }, info) => {
  await context.addCookies([{ name: "mfw_session", value: `leaving-late-export-${info.project.name}-${info.retry}`, url: "http://127.0.0.1:3100" }]);
  const response = await context.request.get("/conta/dados");
  expect(response.status()).toBe(503);
  expect(response.headers()["content-disposition"]).toBeUndefined();
});

test("exportação recusada pelo Core não consulta o Financial", async ({ context }, info) => {
  const token = `limited-export-${info.project.name}-${info.retry}`;
  await context.addCookies([{ name: "mfw_session", value: token, url: "http://127.0.0.1:3100" }]);
  expect((await context.request.get("/conta/dados")).status()).toBe(429);
  expect(await (await context.request.get(`http://127.0.0.1:3101/v1/test/exported/${token}`, { headers: { authorization: `Bearer ${token}` } })).json()).toEqual({ asked: false });
});

test("termos informam o endereço de recurso configurado em execução", async ({ page }) => {
  await page.goto("/termos");
  await expect(page.getByRole("link", { name: "recurso@example.com" })).toHaveAttribute("href", "mailto:recurso@example.com");
});
