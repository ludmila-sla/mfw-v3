import type { Metadata } from "next";
import { connection } from "next/server";

export const metadata: Metadata = { title: "Termos de uso" };

export default async function TermsPage() {
  await connection();
  const support = process.env.MFW_SUPPORT_EMAIL;
  return (
    <article className="section stack">
      <h1>Termos de uso</h1>
      <p role="note"><strong>Rascunho sujeito a revisão jurídica.</strong> Este texto ainda não tem valor contratual.</p>
      <h2>Conta</h2>
      <p>É preciso ter pelo menos 13 anos. Conteúdo para maiores de 18 anos exige idade mínima e ativação na conta. Saques exigem 18 anos.</p>
      <h2>Conteúdo</h2>
      <p>Você continua titular do que publica e autoriza a MFW a exibir e distribuir a obra na plataforma enquanto ela estiver publicada. Publique apenas o que tem direito de publicar.</p>
      <h2>Moderação</h2>
      <p>Denúncias são analisadas em até 5 dias. Obras e contas que violem estes termos podem ser bloqueadas, suspensas ou banidas, com direito de defesa no processo.</p>
      <p>
        Quem for suspenso ou banido não pode criar outra conta, mesmo depois de excluir a atual. Se achar que erramos, envie um recurso por e-mail
        {support ? <> para <a className="link" href={`mailto:${support}`}>{support}</a></> : " ao endereço informado na mensagem de bloqueio"}.
      </p>
      <h2>Assinatura e ganhos</h2>
      <p>A assinatura libera os recursos premium pelo período pago. Ganhos dependem da leitura elegível e de regras ainda a definir.</p>
      <h2>Exclusão</h2>
      <p>Obras excluídas podem ser restauradas por 30 dias. A exclusão da conta segue o mesmo prazo, apaga suas obras e cancela a renovação da assinatura no momento do pedido.</p>
    </article>
  );
}
