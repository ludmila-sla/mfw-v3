import { themes } from "@mfw/design-tokens";
import { useColorScheme } from "react-native";

export const useTheme = () => themes[useColorScheme() === "light" ? "light" : "dark"];
