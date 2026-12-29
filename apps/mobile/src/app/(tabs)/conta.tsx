import { useState } from "react";
import { useAccount } from "../../lib/account";
import { api } from "../../lib/api";
import { errorText } from "../../lib/error-text";
import { googleIdToken } from "../../lib/google";
import { Button, Field, Label, Loading, Screen } from "../../ui/kit";

export default function AccountScreen() {
  const { state, reload, signIn, signOut } = useAccount();
  const [message, setMessage] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  async function run(action: () => Promise<string | null | undefined>) {
    setBusy(true);
    setMessage(null);
    try {
      setMessage((await action()) ?? null);
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Não foi possível concluir.");
    } finally {
      setBusy(false);
    }
  }

  return (
    <Screen>
      {state.status === "loading" && <Loading />}
      {state.status === "unavailable" && (
        <>
          <Label>Serviço indisponível.</Label>
          <Button label="Tentar de novo" onPress={() => run(async () => void (await reload()))} disabled={busy} />
        </>
      )}
      {state.status === "signedOut" && (
        <>
          {state.expired && <Label accessibilityLiveRegion="polite">Sua sessão expirou. Entre novamente.</Label>}
          <Button
            label="Entrar com Google"
            disabled={busy}
            onPress={() =>
              run(async () => {
                const token = await googleIdToken();
                return token ? signIn(token) : null;
              })
            }
          />
        </>
      )}
      {state.status === "signedIn" && (
        <>
          <Label title>{state.account.name ?? "Complete o cadastro"}</Label>
          <Label muted>{state.account.username ? `@${state.account.username}` : state.account.email}</Label>
          {state.account.status === "pending" && <Onboarding phoneVerified={state.account.phoneVerified} busy={busy} run={run} />}
          <Button label="Sair" quiet disabled={busy} onPress={() => run(async () => void (await signOut()))} />
        </>
      )}
      {message && <Label accessibilityLiveRegion="polite">{message}</Label>}
    </Screen>
  );
}

function Onboarding({ phoneVerified, busy, run }: { phoneVerified: boolean; busy: boolean; run: (action: () => Promise<string | null | undefined>) => void }) {
  const { reload } = useAccount();
  const [phone, setPhone] = useState("");
  const [code, setCode] = useState("");
  const [name, setName] = useState("");
  const [username, setUsername] = useState("");
  const [birthDate, setBirthDate] = useState("");

  if (!phoneVerified)
    return (
      <>
        <Field label="Celular com DDI" placeholder="+5511999999999" keyboardType="phone-pad" value={phone} onChangeText={setPhone} />
        <Button
          label="Enviar código"
          disabled={busy}
          onPress={() =>
            run(async () => {
              const { error } = await api.POST("/me/phone", { body: { phone } });
              return error ? errorText(error) : "Código enviado.";
            })
          }
        />
        <Field label="Código" keyboardType="number-pad" maxLength={6} value={code} onChangeText={setCode} />
        <Button
          label="Confirmar código"
          disabled={busy}
          onPress={() =>
            run(async () => {
              const { error } = await api.POST("/me/phone/verify", { body: { code } });
              if (error) return errorText(error);
              await reload();
              return null;
            })
          }
        />
      </>
    );

  return (
    <>
      <Field label="Nome" maxLength={80} value={name} onChangeText={setName} />
      <Field label="Usuário" maxLength={40} autoCapitalize="none" value={username} onChangeText={setUsername} />
      <Field label="Data de nascimento" placeholder="AAAA-MM-DD" maxLength={10} value={birthDate} onChangeText={setBirthDate} />
      <Button
        label="Concluir cadastro"
        disabled={busy}
        onPress={() =>
          run(async () => {
            const { error } = await api.POST("/me/registration", { body: { name, username, birthDate } });
            if (error) return error.message;
            await reload();
            return null;
          })
        }
      />
    </>
  );
}
