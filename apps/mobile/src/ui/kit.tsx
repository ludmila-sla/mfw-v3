import type { ReactNode } from "react";
import { ActivityIndicator, Pressable, ScrollView, Text, TextInput, View, type TextInputProps, type TextProps } from "react-native";
import { useTheme } from "./theme";

export function Screen({ children }: { children: ReactNode }) {
  const theme = useTheme();
  return (
    <ScrollView style={{ flex: 1, backgroundColor: theme.bg }} contentContainerStyle={{ padding: 20, gap: 14 }} keyboardShouldPersistTaps="handled">
      {children}
    </ScrollView>
  );
}

export function Label({ muted, title, style, ...props }: TextProps & { muted?: boolean; title?: boolean }) {
  const theme = useTheme();
  return <Text {...props} style={[{ color: muted ? theme.muted : theme.text, fontSize: title ? 22 : 16, fontWeight: title ? "700" : "400" }, style]} />;
}

export function Button({ label, onPress, disabled, quiet }: { label: string; onPress: () => void; disabled?: boolean; quiet?: boolean }) {
  const theme = useTheme();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled }}
      disabled={disabled}
      onPress={onPress}
      style={{ minHeight: 48, justifyContent: "center", alignItems: "center", borderRadius: 10, paddingHorizontal: 16, opacity: disabled ? 0.5 : 1, backgroundColor: quiet ? theme.surfaceAlt : theme.primary }}
    >
      <Text style={{ color: quiet ? theme.text : theme.onPrimary, fontWeight: "600", fontSize: 16 }}>{label}</Text>
    </Pressable>
  );
}

export function Field({ label, ...props }: TextInputProps & { label: string }) {
  const theme = useTheme();
  return (
    <View style={{ gap: 6 }}>
      <Label muted>{label}</Label>
      <TextInput
        accessibilityLabel={label}
        placeholderTextColor={theme.muted}
        {...props}
        style={{ minHeight: 48, borderWidth: 1, borderColor: theme.field, borderRadius: 10, paddingHorizontal: 12, color: theme.text, backgroundColor: theme.surface }}
      />
    </View>
  );
}

export function Card({ children, onPress, label }: { children: ReactNode; onPress?: () => void; label?: string }) {
  const theme = useTheme();
  return (
    <Pressable accessibilityRole={onPress ? "button" : undefined} accessibilityLabel={label} disabled={!onPress} onPress={onPress} style={{ padding: 14, gap: 6, borderRadius: 12, backgroundColor: theme.surface, borderWidth: 1, borderColor: theme.border }}>
      {children}
    </Pressable>
  );
}

export function Loading() {
  return <ActivityIndicator color={useTheme().primary} />;
}
