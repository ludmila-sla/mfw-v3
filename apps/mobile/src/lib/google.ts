export async function googleIdToken(): Promise<string | null> {
  const webClientId = process.env.EXPO_PUBLIC_GOOGLE_CLIENT_ID;
  if (!webClientId) throw new Error("Login com Google ainda não configurado.");
  const google = await import("@react-native-google-signin/google-signin").catch(() => {
    throw new Error("O login com Google exige o aplicativo instalado, não o Expo Go.");
  });
  google.GoogleSignin.configure({ webClientId });
  await google.GoogleSignin.hasPlayServices();
  const result = await google.GoogleSignin.signIn();
  return result.type === "success" ? result.data.idToken : null;
}
