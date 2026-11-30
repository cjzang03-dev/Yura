// The chat with Yura, and the Today tab (plan + reminders).
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../app_state.dart';
import '../core/util.dart';
import 'theme.dart';

class ChatPanel extends StatefulWidget {
  final YuraState s;
  final VoidCallback onSettings;
  /// Set when the chat lives in the pull-up sheet on the phone dashboard.
  final ScrollController? sheet;
  /// Dragging the top of the sheet (handle and tabs) moves it up or down.
  final GestureDragUpdateCallback? onHandleDrag;
  final GestureDragEndCallback? onHandleDragEnd;
  final VoidCallback? onClose; // back to full-screen Yura
  final bool autofocus; // open with the keyboard up
  final ValueNotifier<int>? focusRequest; // bump to put the cursor in the box
  const ChatPanel({super.key, required this.s, required this.onSettings, this.sheet, this.onHandleDrag, this.onHandleDragEnd, this.onClose, this.autofocus = false, this.focusRequest});
  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  final _input = TextEditingController();
  final _ownScroll = ScrollController();
  ScrollController get _scroll => widget.sheet ?? _ownScroll;
  final _task = TextEditingController();
  final _inputFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    // Opened with the keyboard button: put the cursor in the box (keyboard pops up).
    if (widget.autofocus) WidgetsBinding.instance.addPostFrameCallback((_) => _inputFocus.requestFocus());
    widget.focusRequest?.addListener(_focus);
  }

  void _focus() => WidgetsBinding.instance.addPostFrameCallback((_) => _inputFocus.requestFocus());

  @override
  void dispose() {
    widget.focusRequest?.removeListener(_focus);
    _inputFocus.dispose();
    super.dispose();
  }
  int _lastCount = 0;

  YuraState get s => widget.s;

  void _send() {
    final t = _input.text;
    _input.clear();
    s.send(t);
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (s.chat.length != _lastCount || s.busy) {
      _lastCount = s.chat.length;
      _scrollDown();
    }
    if (s.listening && s.partial.isNotEmpty) _input.text = s.partial;
    final glow = s.glow;
    final openToday = s.life.tasks.where((t) => !t.done && t.date.compareTo(dayKey()) <= 0).length;
    return Container(
      decoration: BoxDecoration(
        color: YuraColors.glass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: YuraColors.line),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 10))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        GestureDetector(
          behavior: HitTestBehavior.translucent,
          onVerticalDragUpdate: widget.onHandleDrag,
          onVerticalDragEnd: widget.onHandleDragEnd,
          child: Column(children: [
        if (widget.sheet != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(width: 38, height: 4, decoration: BoxDecoration(color: YuraColors.muted.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(9))),
          ),
        // Header: tabs, status, new chat, settings
        Padding(
          padding: EdgeInsets.fromLTRB(12, widget.sheet != null ? 4 : 10, 8, widget.sheet != null ? 4 : 10),
          child: Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: glow, shape: BoxShape.circle, boxShadow: [BoxShadow(color: glow, blurRadius: 8)])),
            const SizedBox(width: 8),
            _Tab(label: 'Chat', active: s.tab == 0, glow: glow, onTap: () => setState(() {
                  s.tab = 0;
                  _lastCount = -1; // jump to the newest message
                })),
            _Tab(label: 'Today', badge: openToday, active: s.tab == 1, glow: glow, onTap: () => setState(() => s.tab = 1)),
            const Spacer(),
            Text(s.busy ? 'thinking…' : s.listening ? 'listening…' : 'online', style: const TextStyle(color: YuraColors.muted, fontSize: 12.5)),
            IconButton(tooltip: 'New chat', icon: const Icon(Icons.refresh_rounded, size: 20), onPressed: s.newChat),
            if (widget.sheet == null) IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined, size: 20), onPressed: widget.onSettings),
          ]),
        ),
          ]),
        ),
        const Divider(height: 1, color: YuraColors.line),
        Expanded(child: s.tab == 0 ? _chat(glow) : _today(glow)),
        if (s.tab == 0) _quick(glow),
        if (s.tab == 0) _inputBar(glow),
      ]),
    );
  }

  Widget _chat(Color glow) {
    final items = s.chat;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.all(14),
      itemCount: items.length + (s.busy ? 1 : 0),
      itemBuilder: (_, i) {
        if (i == items.length) return _bubble(const _Typing(), yura: true, glow: glow);
        final c = items[i];
        if (c.role == 'hiro') {
          return _bubble(Text(c.text, style: const TextStyle(fontSize: 15, height: 1.4)), yura: false, glow: glow);
        }
        if (c.role == 'note') {
          return Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (c.text.isNotEmpty) Text(c.text, style: const TextStyle(color: YuraColors.muted, fontSize: 13.5, height: 1.4)),
                if (c.url != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: c.soft
                        ? OutlinedButton(onPressed: () => s.launcher.openUrl(c.url!), style: OutlinedButton.styleFrom(side: BorderSide(color: glow)), child: Text(c.button ?? 'Open'))
                        : FilledButton(onPressed: () => s.launcher.openUrl(c.url!), style: FilledButton.styleFrom(backgroundColor: glow, foregroundColor: const Color(0xFF120D1F)), child: Text(c.button ?? 'Open')),
                  ),
              ]),
            ),
          );
        }
        return _bubble(RichMessage(c.text), yura: true, glow: glow, error: c.error);
      },
    );
  }

  Widget _bubble(Widget child, {required bool yura, required Color glow, bool error = false}) {
    return Align(
      alignment: yura ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
          color: yura ? YuraColors.glass2 : null,
          gradient: yura ? null : const LinearGradient(colors: [Color(0xFF5B3BB0), Color(0xFF3A2A7A)]),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(yura ? 4 : 16), topRight: Radius.circular(yura ? 16 : 4),
            bottomLeft: const Radius.circular(16), bottomRight: const Radius.circular(16)),
          border: yura ? Border(left: BorderSide(color: error ? const Color(0xFFFF6B6B) : glow, width: 3)) : null,
        ),
        child: child,
      ),
    );
  }

  /// One-tap ideas above the input.
  Widget _quick(Color glow) {
    const ideas = [
      ('📅', 'Plan my day', 'Plan my day'),
      ('⏰', 'Remind me', 'Remind me '),
      ('🔥', 'Roast me', 'Roast me'),
      ('☕', 'Go out', "Let's go somewhere"),
      ('📚', 'Teach me', 'Teach me something new'),
    ];
    return SizedBox(
      height: 38,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
        for (final (icon, label, say) in ideas)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ActionChip(
              label: Text('$icon $label', style: const TextStyle(fontSize: 13)),
              backgroundColor: YuraColors.field,
              side: BorderSide(color: glow.withValues(alpha: 0.35)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
              visualDensity: VisualDensity.compact,
              onPressed: s.busy
                  ? null
                  : () {
                      if (say.endsWith(' ')) {
                        _input.text = say; // he finishes the sentence
                        _input.selection = TextSelection.collapsed(offset: say.length);
                      } else {
                        s.send(say);
                      }
                    },
            ),
          ),
      ]),
    );
  }

  Widget _inputBar(Color glow) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Row(children: [
        IconButton.filledTonal(
          tooltip: 'Talk',
          onPressed: s.talk,
          style: IconButton.styleFrom(backgroundColor: s.listening ? glow : YuraColors.field, foregroundColor: s.listening ? const Color(0xFF120D1F) : glow),
          icon: Icon(s.listening ? Icons.stop_rounded : Icons.mic_rounded),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: _input,
            focusNode: _inputFocus,
            onSubmitted: (_) => _send(),
            textInputAction: TextInputAction.send,
            minLines: 1,
            maxLines: 4,
            decoration: inputStyle('Talk to Yura…', glow),
          ),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: s.busy ? null : _send,
          style: FilledButton.styleFrom(backgroundColor: glow, foregroundColor: const Color(0xFF120D1F), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16)),
          child: const Text('Send', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ]),
    );
  }

  Widget _today(Color glow) {
    final today = dayKey();
    final tomorrow = dayKey(DateTime.now().add(const Duration(days: 1)));
    final tasks = s.life.tasks;
    final rems = s.life.reminders;
    return ListView(controller: widget.sheet, padding: const EdgeInsets.all(14), children: [
      Text(DateFormat('EEEE, MMMM d').format(DateTime.now()), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      const SizedBox(height: 10),
      Text('📅 Plan', style: TextStyle(color: glow, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      if (tasks.isEmpty) const Text('Nothing planned. Ask Yura to “plan my day”.', style: TextStyle(color: YuraColors.muted)),
      for (final t in tasks)
        _Row(
          leading: Checkbox(value: t.done, activeColor: glow, onChanged: (v) async {
            await s.life.setDoneById(t.id, v ?? false);
            setState(() {});
          }),
          text: t.text,
          done: t.done,
          when: t.date == today ? (t.time.isEmpty ? 'today' : t.time) : '${t.date == tomorrow ? 'tomorrow' : t.date}${t.time.isNotEmpty ? ' ${t.time}' : ''}',
          late: !t.done && t.date.compareTo(today) < 0,
          onDelete: () async {
            await s.life.removeTaskById(t.id);
            setState(() {});
          },
        ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Expanded(child: TextField(controller: _task, decoration: inputStyle('Add a task…', glow), onSubmitted: (_) => _addTask())),
          const SizedBox(width: 6),
          OutlinedButton(onPressed: _addTask, child: const Text('Add')),
        ]),
      ),
      const SizedBox(height: 16),
      Text('⏰ Reminders', style: TextStyle(color: glow, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      if (rems.isEmpty) const Text('No reminders.', style: TextStyle(color: YuraColors.muted)),
      for (final r in rems)
        _Row(
          leading: const Padding(padding: EdgeInsets.all(8), child: Text('⏰')),
          text: r.text,
          when: niceWhen(r.at),
          extra: IconButton(tooltip: 'Add to Google Calendar', icon: const Text('📅'), onPressed: () => s.launcher.openUrl(calendarLink(r.text, r.at))),
          onDelete: () async {
            await s.life.removeReminderById(r.id);
            await s.cancelReminder(r);
            setState(() {});
          },
        ),
      const SizedBox(height: 16),
      Text('📒 Notebook', style: TextStyle(color: glow, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      if (s.extras.notes.isEmpty) const Text('No notes yet. Say “note this idea…”.', style: TextStyle(color: YuraColors.muted)),
      for (final n in s.extras.notes.reversed.take(30))
        _Row(
          leading: const Padding(padding: EdgeInsets.all(8), child: Text('📝')),
          text: n.text,
          when: n.tag.isEmpty ? '' : '#${n.tag}',
          onDelete: () async {
            final i = s.extras.notes.indexOf(n) + 1;
            await s.extras.removeNote(i);
            setState(() {});
          },
        ),
      if (s.extras.words.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('📖 Dzongkha you taught Yura (${s.extras.words.length})', style: TextStyle(color: glow, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final w in s.extras.words)
            Chip(label: Text('${w.dz} = ${w.en}', style: const TextStyle(fontSize: 12.5)), visualDensity: VisualDensity.compact),
        ]),
      ],
      const SizedBox(height: 12),
      const Text('Tip: just tell Yura, “remind me at 5 to call Mom”, “plan my day”, or “note this idea…”.', style: TextStyle(color: YuraColors.muted, fontSize: 12.5)),
    ]);
  }

  Future<void> _addTask() async {
    if (_task.text.trim().isEmpty) return;
    await s.life.addTask(_task.text);
    _task.clear();
    setState(() {});
  }
}

class _Tab extends StatelessWidget {
  final String label;
  final bool active;
  final int badge;
  final Color glow;
  final VoidCallback onTap;
  const _Tab({required this.label, required this.active, required this.glow, required this.onTap, this.badge = 0});
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: active ? YuraColors.glass2 : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: active ? Border(bottom: BorderSide(color: glow, width: 2)) : null,
          ),
          child: Row(children: [
            Text(label, style: TextStyle(color: active ? YuraColors.text : YuraColors.muted, fontSize: 13.5)),
            if (badge > 0) ...[
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: glow, borderRadius: BorderRadius.circular(99)),
                child: Text('$badge', style: const TextStyle(color: Color(0xFF120D1F), fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ]),
        ),
      );
}

class _Row extends StatelessWidget {
  final Widget leading;
  final String text, when;
  final bool done, late;
  final Widget? extra;
  final VoidCallback onDelete;
  const _Row({required this.leading, required this.text, required this.when, required this.onDelete, this.done = false, this.late = false, this.extra});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(color: YuraColors.field, borderRadius: BorderRadius.circular(12), border: Border.all(color: YuraColors.line)),
        child: Row(children: [
          leading,
          Expanded(
            child: Text(text, style: TextStyle(decoration: done ? TextDecoration.lineThrough : null, color: done ? YuraColors.muted : YuraColors.text)),
          ),
          Text(when, style: TextStyle(fontSize: 12, color: late ? const Color(0xFFFF8A8A) : YuraColors.muted)),
          ?extra,
          IconButton(tooltip: 'Delete', icon: const Icon(Icons.close_rounded, size: 18, color: YuraColors.muted), onPressed: onDelete),
        ]),
      );
}

class _Typing extends StatefulWidget {
  const _Typing();
  @override
  State<_Typing> createState() => _TypingState();
}

class _TypingState extends State<_Typing> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 3; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: YuraColors.muted.withValues(alpha: 0.3 + 0.7 * ((_c.value * 3 - i) % 3 < 1 ? 1 : 0)),
                shape: BoxShape.circle,
              ),
            ),
        ]),
      );
}

/// Very small markdown: **bold**, *italic*, `code`, and - lists.
class RichMessage extends StatelessWidget {
  final String text;
  const RichMessage(this.text, {super.key});

  List<InlineSpan> _inline(String s) {
    final spans = <InlineSpan>[];
    final re = RegExp(r'\*\*([^*]+)\*\*|\*([^*\n]+)\*|`([^`]+)`');
    var i = 0;
    for (final m in re.allMatches(s)) {
      if (m.start > i) spans.add(TextSpan(text: s.substring(i, m.start)));
      if (m.group(1) != null) spans.add(TextSpan(text: m.group(1), style: const TextStyle(fontWeight: FontWeight.w700)));
      if (m.group(2) != null) spans.add(TextSpan(text: m.group(2), style: const TextStyle(fontStyle: FontStyle.italic)));
      if (m.group(3) != null) spans.add(TextSpan(text: m.group(3), style: const TextStyle(fontFamily: 'monospace', backgroundColor: Color(0x22FFFFFF))));
      i = m.end;
    }
    if (i < s.length) spans.add(TextSpan(text: s.substring(i)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n').where((l) => l.trim().isNotEmpty);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final l in lines)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: () {
            final li = RegExp(r'^\s*(?:[-•*]|\d+[.)])\s+(.*)').firstMatch(l);
            final body = Text.rich(TextSpan(children: _inline(li?.group(1) ?? l)), style: const TextStyle(fontSize: 15, height: 1.45));
            return li == null ? body : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('•  '), Expanded(child: body)]);
          }(),
        ),
    ]);
  }
}
