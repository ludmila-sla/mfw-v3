export const THEME_KEY = "mfw:theme";

export const themeBootScript = `try{var t=localStorage.getItem("${THEME_KEY}");if(t==="light"||t==="sepia"||t==="dark")document.documentElement.dataset.theme=t}catch(e){}`;
