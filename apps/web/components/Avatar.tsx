export function Avatar({ name, large, src }: { name: string; large?: boolean; src?: string | null }) {
  const hue = 260 + ([...name].reduce((sum, c) => sum + c.charCodeAt(0), 0) % 70);
  const initials = name.split(" ").map((part) => part[0]).slice(0, 2).join("");
  const className = large ? "avatar avatar-lg" : "avatar";
  if (src) return <img className={className} src={src} alt="" style={{ objectFit: "cover" }} />;
  return (
    <span className={className} style={{ background: `hsl(${hue} 60% 40%)` }} aria-hidden="true">
      {initials}
    </span>
  );
}
