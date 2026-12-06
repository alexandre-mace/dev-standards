import { startStimulusApp } from "@symfony/reprise/stimulus";
import { ReactController } from "@/lib/reactIslands";

const app = startStimulusApp();
// app.register("clipboard", Clipboard) ferait un contrôleur maison
app.register('symfony--ux-react--react', ReactController);
navigator.serviceWorker.register("/sw.js", { scope: "/" });
Chart.register(Tooltip, Legend);
