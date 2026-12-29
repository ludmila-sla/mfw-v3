import { Stack } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { AccountProvider } from "../lib/account";
import { useTheme } from "../ui/theme";

export default function RootLayout() {
  const theme = useTheme();
  return (
    <AccountProvider>
      <StatusBar style="auto" />
      <Stack screenOptions={{ headerStyle: { backgroundColor: theme.surface }, headerTintColor: theme.text, contentStyle: { backgroundColor: theme.bg } }}>
        <Stack.Screen name="(tabs)" options={{ headerShown: false }} />
      </Stack>
    </AccountProvider>
  );
}
