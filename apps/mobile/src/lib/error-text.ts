export const errorText = (error: { message: string; fields?: Record<string, string> }) => Object.values(error.fields ?? {})[0] ?? error.message;
