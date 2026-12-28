import type { Metadata } from "next";
import Link from "next/link";
import { GoogleButton, PhoneForms, RegistrationForm } from "@/components/AccountForms";
import { currentAccount } from "@/lib/session";
import { logout } from "./actions";

export const metadata: Metadata = { title: "Conta" };

export default async function AccountPage() {
  const { account, unavailable } = await currentAccount();
  const clientId = process.env.MFW_GOOGLE_CLIENT_ID;

  const step = () => {
    if (unavailable) return <p role="alert">Serviço indisponível. Tente novamente em instantes.</p>;
    if (!account)
      return clientId ? <GoogleButton clientId={clientId} /> : <p>O login com Google ainda não está configurado.</p>;
    if (account.status === "active")
      return (
        <>
          <p>Você entrou como <strong>{account.name}</strong> (@{account.username}).</p>
          <p><Link className="link" href="/conta">Editar perfil</Link></p>
        </>
      );
    return account.phoneVerified ? <RegistrationForm /> : <PhoneForms />;
  };

  return (
    <section className="section card account stack">
      <h1>{account?.status === "pending" ? "Concluir cadastro" : "Conta"}</h1>
      {step()}
      {account && (
        <form action={logout}>
          <button className="btn btn-small">Sair</button>
        </form>
      )}
    </section>
  );
}
