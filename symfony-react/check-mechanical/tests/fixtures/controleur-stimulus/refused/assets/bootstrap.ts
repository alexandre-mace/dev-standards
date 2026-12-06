import { startStimulusApp } from "@symfony/reprise/stimulus";
import { ReactController } from "@/lib/reactIslands";
import Clipboard from "@/lib/Clipboard";

const app = startStimulusApp();
app.register("symfony--ux-react--react", ReactController);
app.register("clipboard", Clipboard);
