import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../models/game_models.dart';
import '../theme/app_theme.dart';

class GameChatPanel extends StatefulWidget {
  const GameChatPanel({
    super.key,
    required this.messages,
    required this.channel,
    required this.showWolfTab,
    required this.showGhostTab,
    required this.isAlive,
    required this.micOn,
    required this.onMic,
    required this.onChannel,
    required this.onSend,
    required this.onReaction,
  });

  final List<GameChatMessage> messages;
  final ChatChannel channel;
  final bool showWolfTab;
  final bool showGhostTab;
  final bool isAlive;
  final bool micOn;
  final VoidCallback onMic;
  final ValueChanged<ChatChannel> onChannel;
  final void Function(String, ChatChannel) onSend;
  final void Function(String, ChatChannel) onReaction;

  @override
  State<GameChatPanel> createState() => _GameChatPanelState();
}

class _GameChatPanelState extends State<GameChatPanel> {
  final _messageController = TextEditingController();
  final _messageScroll = ScrollController();

  ChatChannel get effectiveChannel =>
      !widget.isAlive
          ? ChatChannel.ghosts
          : widget.channel == ChatChannel.wolves && widget.showWolfTab
          ? ChatChannel.wolves
          : ChatChannel.public;

  @override
  void dispose() {
    _messageController.dispose();
    _messageScroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    widget.onSend(trimmed, effectiveChannel);
    _messageController.clear();
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_messageScroll.hasClients) {
        _messageScroll.animateTo(
          _messageScroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => Container(
    height: 194,
    decoration: BoxDecoration(
      color: const Color(0xFF101218).withValues(alpha: .92),
      border: Border(
        top: BorderSide(color: Colors.white.withValues(alpha: .07)),
      ),
    ),
    child: Column(
      children: [
        ChatHeader(
          channel: effectiveChannel,
          showWolfTab: widget.showWolfTab,
          showGhostTab: widget.showGhostTab,
          isAlive: widget.isAlive,
          micOn: widget.micOn,
          onMic: widget.onMic,
          onChannel: widget.onChannel,
        ),
        ChatMessageList(
          messages: widget.messages,
          scrollController: _messageScroll,
        ),
        ChatComposer(
          channel: effectiveChannel,
          controller: _messageController,
          onSend: _send,
          onReaction: widget.onReaction,
        ),
      ],
    ),
  );
}

class ChatHeader extends StatelessWidget {
  const ChatHeader({
    super.key,
    required this.channel,
    required this.showWolfTab,
    required this.showGhostTab,
    required this.isAlive,
    required this.micOn,
    required this.onMic,
    required this.onChannel,
  });

  final ChatChannel channel;
  final bool showWolfTab;
  final bool showGhostTab;
  final bool isAlive;
  final bool micOn;
  final VoidCallback onMic;
  final ValueChanged<ChatChannel> onChannel;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 39,
    child: Row(
      children: [
        ChatTab(
          label: 'Village',
          tab: ChatChannel.public,
          active: channel,
          enabled: isAlive,
          onTap: onChannel,
        ),
        if (showWolfTab)
          ChatTab(
            label: 'Wolf den',
            tab: ChatChannel.wolves,
            active: channel,
            enabled: true,
            onTap: onChannel,
          ),
        if (showGhostTab)
          ChatTab(
            label: 'Ghosts',
            tab: ChatChannel.ghosts,
            active: channel,
            enabled: true,
            onTap: onChannel,
          ),
        const Spacer(),
        const Icon(LucideIcons.radio, size: 13, color: AppTheme.muted),
        const SizedBox(width: 5),
        const Text(
          'VOICE',
          style: TextStyle(
            color: AppTheme.muted,
            fontSize: 8,
            letterSpacing: 1,
            fontWeight: FontWeight.w800,
          ),
        ),
        IconButton(
          onPressed: onMic,
          visualDensity: VisualDensity.compact,
          tooltip: micOn ? 'Release microphone' : 'Hold to talk',
          icon: Icon(
            micOn ? LucideIcons.mic : LucideIcons.micOff,
            color: micOn ? const Color(0xFF52D5A7) : AppTheme.muted,
            size: 17,
          ),
        ),
      ],
    ),
  );
}

class ChatTab extends StatelessWidget {
  const ChatTab({
    super.key,
    required this.label,
    required this.tab,
    required this.active,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final ChatChannel tab;
  final ChatChannel active;
  final bool enabled;
  final ValueChanged<ChatChannel> onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: enabled ? () => onTap(tab) : null,
    child: Container(
      margin: const EdgeInsets.only(left: 7, top: 5, bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color:
            active == tab
                ? (tab == ChatChannel.wolves
                    ? const Color(0xFF763E53)
                    : AppTheme.nightIndigo.withValues(alpha: .18))
                : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color:
              active == tab
                  ? Colors.white
                  : enabled
                  ? AppTheme.muted
                  : AppTheme.muted.withValues(alpha: .5),
        ),
      ),
    ),
  );
}

class ChatMessageList extends StatelessWidget {
  const ChatMessageList({
    super.key,
    required this.messages,
    required this.scrollController,
  });

  final List<GameChatMessage> messages;
  final ScrollController scrollController;

  @override
  Widget build(BuildContext context) => Expanded(
    child: ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(13, 3, 13, 4),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        return ChatMessage(message: message);
      },
    ),
  );
}

class ChatMessage extends StatelessWidget {
  const ChatMessage({super.key, required this.message});

  final GameChatMessage message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Text.rich(
      TextSpan(
        children: [
          if (!message.system)
            TextSpan(
              text: '${message.senderName}: ',
              style: const TextStyle(
                color: Color(0xFFEC9DBD),
                fontWeight: FontWeight.w800,
              ),
            ),
          TextSpan(
            text: message.text,
            style: TextStyle(
              color:
                  message.system
                      ? AppTheme.accent
                      : Colors.white.withValues(alpha: .91),
              fontStyle: message.system ? FontStyle.italic : FontStyle.normal,
            ),
          ),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 10, height: 1.2),
    ),
  );
}

class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.channel,
    required this.controller,
    required this.onSend,
    required this.onReaction,
  });

  final ChatChannel channel;
  final TextEditingController controller;
  final ValueChanged<String> onSend;
  final void Function(String, ChatChannel) onReaction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final emoji in const ['😂', '👀', '❤️'])
        InkWell(
          onTap: () => onReaction(emoji, channel),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 2, 4),
            child: Text(emoji, style: const TextStyle(fontSize: 16)),
          ),
        ),
      Expanded(
        child: TextField(
          controller: controller,
          textInputAction: TextInputAction.send,
          onSubmitted: onSend,
          decoration: InputDecoration(
            hintText:
                channel == ChatChannel.wolves
                    ? 'Whisper to the pack…'
                    : channel == ChatChannel.ghosts
                    ? 'Message the ghosts…'
                    : 'Say something…',
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 11,
              vertical: 8,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(18),
              borderSide: BorderSide.none,
            ),
            filled: true,
            fillColor: Colors.white.withValues(alpha: .06),
          ),
          style: const TextStyle(fontSize: 11),
        ),
      ),
      IconButton(
        onPressed: () => onSend(controller.text),
        visualDensity: VisualDensity.compact,
        tooltip: 'Send message',
        icon: const Icon(LucideIcons.send, size: 17, color: AppTheme.accent),
      ),
    ],
  );
}
