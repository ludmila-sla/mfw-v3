import { Tabs } from "expo-router";
import { useTheme } from "../../ui/theme";

export default function TabsLayout() {
  const theme = useTheme();
  return (
    <Tabs
      screenOptions={{
        headerStyle: { backgroundColor: theme.surface },
        headerTintColor: theme.text,
        headerTitle: "my favorite wor(l)d",
        tabBarStyle: { backgroundColor: theme.surface, borderTopColor: theme.border },
        tabBarActiveTintColor: theme.primary,
        tabBarInactiveTintColor: theme.muted,
        tabBarIconStyle: { display: "none" },
        tabBarLabelStyle: { fontSize: 14 },
        sceneStyle: { backgroundColor: theme.bg },
      }}
    >
      <Tabs.Screen name="index" options={{ title: "Descobrir" }} />
      <Tabs.Screen name="baixados" options={{ title: "Baixados" }} />
      <Tabs.Screen name="conta" options={{ title: "Conta" }} />
    </Tabs>
  );
}
