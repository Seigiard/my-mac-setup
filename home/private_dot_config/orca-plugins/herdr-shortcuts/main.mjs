import { deleteFocusedWorkspace } from "./delete-workspace.mjs";

export default function activate(orca) {
  orca.commands.register("workspace.deleteCurrent", () => deleteFocusedWorkspace({ host: orca.host }));
}
