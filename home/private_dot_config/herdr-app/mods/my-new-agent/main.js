import { View, div } from "gpui-kit";
import { v_flex, h_flex, InputState, Input, Scrollbar, ScrollHandle } from "gpui-base";
import { spaces, panes, focused, shared, run, openOverlay, closeOverlay, props, theme } from "herdr";
import { paletteRows, startPlan } from "./palette.js";

export default class NewAgent extends View {
  init(_props, cx) {
    this.current = focused()?.space ?? null;
    this.text = "";
    this.handle = cx.focus_handle();
    this.input = InputState.new({ value: "", placeholder: "Search repositories and spaces" });
    this.inputFocused = true;
    this.selectedKey = null;
    this.scroll = ScrollHandle.new();
    this.input.on("change", (_e, cx) => {
      this.text = this.input.value();
      cx.notify();
    });
    this.input.on("focus", (_e, cx) => {
      this.inputFocused = true;
      cx.notify();
    });
    this.input.on("blur", (_e, cx) => {
      this.inputFocused = false;
      cx.notify();
    });
    this.input.focus();
    cx.timer.after(600, () => this.input.focus());
  }

  list() {
    const open = panes();

    // A space on another machine can have no folder of its own: its first terminal says where it is.
    const located = spaces().map((space) => {
      const tabs = new Set((space.tabs ?? []).map((tab) => tab.id));

      return { ...space, folder: space.folder || open.find((pane) => tabs.has(pane.tab) && pane.cwd)?.cwd || null };
    });

    const list = paletteRows(located, shared("my-spaces.origins") ?? {}, this.text, this.current);
    const at = list.rows.findIndex((row) => row.key === this.selectedKey);

    return { rows: list.rows, selected: at < 0 ? list.selected : at };
  }

  start(row, mode) {
    if (!row) return;
    const agents = shared("new-menu.agents")?.[row.machine ?? ""] ?? [];
    const claude = agents.find((agent) => agent.key === "claude" && agent.installed)?.run ?? ["claude"];
    const plan = startPlan(row, mode, claude);
    closeOverlay(props().overlay);

    if (plan.kind === "worktree") openOverlay({ mod: "my-worktree", kind: "dialog", width: 460, height: 280, props: plan.props });
    else run(plan.command, plan.args);
  }

  key(e, cx) {
    if (e.key === "escape") {
      closeOverlay(props().overlay);
      cx.stop_propagation();

      return;
    }

    const { rows, selected } = this.list();

    if (e.key === "enter") this.start(rows[selected], e.modifiers.shift ? "main" : "worktree");
    else if ((e.key === "down" || e.key === "up") && rows.length)
      this.selectedKey = rows[(selected + (e.key === "down" ? 1 : rows.length - 1)) % rows.length].key;
    else return;
    cx.stop_propagation();
    cx.notify();
  }

  render() {
    const t = theme();
    const { rows, selected } = this.list();
    const machines = new Set(rows.map((row) => row.machine));
    const items = [];

    this.selectedKey = rows[selected]?.key ?? null;

    if (selected < 0) this.scrolledKey = null;

    rows.forEach((row, i) => {
      if (machines.size > 1 && (i === 0 || rows[i - 1].machine !== row.machine)) {
        items.push(
          div()
            .px(10)
            .pt(8)
            .pb(4)
            .text_size(11)
            .text_color(t.dim)
            .child(row.machine ?? "This computer"),
        );
      }

      if (i === selected && (this.scrolledKey !== row.key || this.scrolledIndex !== items.length)) {
        this.scroll.scroll_to_item(items.length);
        this.scrolledKey = row.key;
        this.scrolledIndex = items.length;
      }

      items.push(
        v_flex()
          .id(`agent-row-${i}`)
          .flex_none()
          .h(44)
          .px(10)
          .justify_center()
          .rounded(7)
          .cursor_pointer()
          .when(i === selected, (el) => el.bg(t.selected))
          .when(i !== selected, (el) => el.hover((s) => s.bg(t.hover)))
          .on_click((_e, cx) => {
            this.selectedKey = row.key;
            cx.notify();
          })
          .child(div().truncate().text_color(t.foreground).child(row.name))
          .child(
            div()
              .truncate()
              .text_size(11.5)
              .text_color(t.dim)
              .child(row.folder ?? ""),
          ),
      );
    });

    const button = (id, label, mode) =>
      div()
        .id(id)
        .px(10)
        .py(7)
        .rounded(6)
        .cursor_pointer()
        .text_color(t.foreground)
        .hover((s) => s.bg(t.hover))
        .on_click(() => this.start(rows[selected], mode))
        .child(label);

    return v_flex()
      .id("new-agent")
      .track_focus(this.handle)
      .on_key_down((e, cx) => this.key(e, cx))
      .size_full()
      .p(16)
      .gap(10)
      .bg(t.popover)
      .text_size(13)
      .child(div().font_semibold().text_color(t.foreground).child("New agent"))
      .child(
        Input.new(this.input)
          .h(32)
          .px(10)
          .items_center()
          .rounded(6)
          .border(1)
          .border_color(this.inputFocused ? t.accent : t.input)
          .bg(t.background)
          .text_color(t.foreground),
      )
      .child(
        div()
          .relative()
          .flex_1()
          .min_h(0)
          .child(
            v_flex()
              .id("agent-list")
              .size_full()
              .overflow_y_scroll()
              .track_scroll(this.scroll)
              .children(items)
              .when(rows.length === 0, (el) => el.child(div().p(10).text_color(t.dim).child("No matching spaces."))),
          )
          .child(Scrollbar.vertical("agent-list").absolute().inset_0()),
      )
      .child(
        h_flex()
          .justify_end()
          .gap(8)
          .child(button("start-main", "Start in main ⇧↵", "main"))
          .child(button("start-worktree", "Start in worktree ↵", "worktree")),
      );
  }
}
