import type { Metadata } from "next";

export const metadata: Metadata = { title: "Política de privacidade" };

export default function PrivacyPage() {
  return (
    <article className="section stack">
      <h1>Política de privacidade</h1>
      <p role="note"><strong>Rascunho sujeito a revisão jurídica.</strong> Este texto ainda não tem valor contratual.</p>
      <h2>Dados tratados</h2>
      <ul>
        <li>Conta: e-mail e identificador do Google, celular, nome, usuário, data de nascimento, bio e foto.</li>
        <li>Uso: progresso, histórico, favoritos, marcadores, listas, comentários, avaliações, seguidores e bloqueios.</li>
        <li>Leitura: tempo de leitura por capítulo e por dia, usado para remunerar autores, e aparelhos autorizados para leitura offline.</li>
        <li>Financeiro: assinaturas, pagamentos, ganhos e saques.</li>
        <li>Segurança: denúncias, processos de moderação, registros de auditoria e logs técnicos.</li>
      </ul>
      <h2>Para que usamos</h2>
      <p>Prestar o serviço, remunerar autores, aplicar a idade mínima de 13 anos e a restrição a conteúdo 18+, moderar conteúdo, prevenir fraude e cumprir obrigações legais.</p>
      <h2>Seus direitos</h2>
      <p>Em <a className="link" href="/conta">Editar perfil</a> você baixa seus dados e pede a exclusão da conta. A exclusão acontece 30 dias depois do pedido e pode ser cancelada nesse prazo.</p>
      <h2>O que permanece após a exclusão</h2>
      <p>Registros financeiros, tempo de leitura usado em remuneração, denúncias, processos, banimentos e auditoria são mantidos pelo prazo exigido por lei ou para defesa de direitos, sem seu nome, e-mail ou celular no perfil.</p>
    </article>
  );
}
