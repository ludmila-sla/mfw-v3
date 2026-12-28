"use client";

import Script from "next/script";
import { useActionState, useRef, useState } from "react";
import { login, register, sendCode, verifyCode, type FormState } from "@/app/(site)/entrar/actions";

declare global {
  interface Window {
    google?: {
      accounts: {
        id: {
          initialize(options: { client_id: string; callback: (reply: { credential: string }) => void }): void;
          renderButton(parent: HTMLElement, options: { theme: string; size: string; locale: string }): void;
        };
      };
    };
  }
}

export function GoogleButton({ clientId }: { clientId: string }) {
  const target = useRef<HTMLDivElement>(null);
  const [message, setMessage] = useState<string>();

  const ready = () => {
    const google = window.google?.accounts.id;
    if (!google || !target.current) return;
    google.initialize({
      client_id: clientId,
      callback: async ({ credential }) => setMessage((await login(credential)).message),
    });
    google.renderButton(target.current, { theme: "filled_black", size: "large", locale: "pt-BR" });
  };

  return (
    <>
      <Script src="https://accounts.google.com/gsi/client" onReady={ready} />
      <div ref={target} />
      <p role="alert">{message}</p>
    </>
  );
}

type FieldProps = React.InputHTMLAttributes<HTMLInputElement> & { name: string; label: string; error?: string };

function Field({ label, error, ...input }: FieldProps) {
  return (
    <label className="field">
      {label}
      <input className="input" required aria-invalid={Boolean(error)} {...input} />
      {error && <span role="alert">{error}</span>}
    </label>
  );
}

const initial: FormState = {};

export function PhoneForms() {
  const [sent, send, sending] = useActionState(sendCode, initial);
  const [checked, verify, verifying] = useActionState(verifyCode, initial);
  const [haveCode, setHaveCode] = useState(false);

  return (
    <>
      <form action={send}>
        <Field name="phone" label="Celular" type="tel" autoComplete="tel" placeholder="+55 11 99999-9999" defaultValue={sent.phone} error={sent.fields?.phone} />
        <p role="alert">{sent.message}</p>
        <button className="btn" disabled={sending}>{sent.sent ? "Reenviar código" : "Enviar código"}</button>
      </form>
      {!sent.sent && !haveCode && (
        <button type="button" className="btn btn-small" onClick={() => setHaveCode(true)}>Já tenho um código</button>
      )}
      {(sent.sent || haveCode) && (
        <form action={verify}>
          {sent.sent && <p role="status">Enviamos um código para {sent.phone}.</p>}
          <Field name="code" label="Código de 6 dígitos" inputMode="numeric" autoComplete="one-time-code" maxLength={6} error={checked.fields?.code} />
          <p role="alert">{checked.message}</p>
          <button className="btn btn-primary" disabled={verifying}>Verificar</button>
        </form>
      )}
    </>
  );
}

export function RegistrationForm() {
  const [state, action, pending] = useActionState(register, initial);
  const [values, setValues] = useState({ name: "", username: "", birthDate: "" });
  const bind = (name: keyof typeof values) => ({
    name,
    value: values[name],
    error: state.fields?.[name],
    onChange: (event: React.ChangeEvent<HTMLInputElement>) => setValues({ ...values, [name]: event.target.value }),
  });

  return (
    <form action={action}>
      <Field {...bind("name")} label="Nome" autoComplete="name" maxLength={80} />
      <Field {...bind("username")} label="Nome de usuário" autoComplete="username" maxLength={40} />
      <Field {...bind("birthDate")} label="Data de nascimento" type="date" autoComplete="bday" />
      <p role="alert">{state.message}</p>
      <button className="btn btn-primary" disabled={pending}>Concluir cadastro</button>
    </form>
  );
}
