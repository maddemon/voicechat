import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_chat_core/flutter_chat_core.dart';
import 'package:provider/provider.dart';

class OptimizedChatList extends StatefulWidget {
  final ScrollController scrollController;
  final ChatItem itemBuilder;
  final ScrollPhysics physics;

  const OptimizedChatList({
    super.key,
    required this.scrollController,
    required this.itemBuilder,
    this.physics = const AlwaysScrollableScrollPhysics(),
  });

  @override
  State<OptimizedChatList> createState() => _OptimizedChatListState();
}

class _OptimizedChatListState extends State<OptimizedChatList> {
  late final ChatController _chatController;
  late List<Message> _messages;
  late final StreamSubscription<ChatOperation> _subscription;
  static const _completedAnimation = AlwaysStoppedAnimation(1.0);

  final _showScrollToBottom = ValueNotifier<bool>(false);
  late bool _reverse;

  @override
  void initState() {
    super.initState();
    _chatController = context.read<ChatController>();
    _messages = List.of(_chatController.messages);
    _reverse = _shouldReverse(_messages);
    _subscription = _chatController.operationsStream.listen(_handleOperation);
    widget.scrollController.addListener(_onScroll);
  }

  void _handleOperation(ChatOperation op) {
    switch (op.type) {
      case ChatOperationType.insert:
        _messages.insert(op.index!, op.message!);
      case ChatOperationType.insertAll:
        _messages.insertAll(op.index!, op.messages!);
      case ChatOperationType.remove:
        _messages.removeAt(op.index!);
      case ChatOperationType.update:
        _messages[op.index!] = op.message!;
      case ChatOperationType.set:
        _messages = List.of(op.messages!);
        _reverse = _shouldReverse(_messages);
    }
    if (mounted) setState(() {});
  }

  static bool _shouldReverse(List<Message> messages) {
    if (messages.length > 8) return true;
    int totalChars = 0;
    for (final msg in messages) {
      if (msg is TextMessage) totalChars += msg.text.length;
    }
    return totalChars > 2000;
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients) return;
    final maxScroll = widget.scrollController.position.maxScrollExtent;
    final offset = widget.scrollController.offset;
    if (_reverse) {
      _showScrollToBottom.value = offset > 50;
    } else {
      _showScrollToBottom.value = maxScroll > 0 && offset < maxScroll - 50;
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    _subscription.cancel();
    _showScrollToBottom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ListView.builder(
          controller: widget.scrollController,
          reverse: _reverse,
          cacheExtent: 800,
          physics: widget.physics,
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: _messages.length,
          itemBuilder: (context, index) {
            final message = _reverse
                ? _messages[_messages.length - 1 - index]
                : _messages[index];
            return _KeepAliveItem(
              key: ValueKey(message.id),
              index: index,
              message: message,
              itemBuilder: widget.itemBuilder,
              animation: _completedAnimation,
            );
          },
        ),
        _ScrollToBottomButton(
          scrollController: widget.scrollController,
          showNotifier: _showScrollToBottom,
          reverse: _reverse,
        ),
      ],
    );
  }
}

class _KeepAliveItem extends StatefulWidget {
  final int index;
  final Message message;
  final ChatItem itemBuilder;
  final Animation<double> animation;

  const _KeepAliveItem({
    super.key,
    required this.index,
    required this.message,
    required this.itemBuilder,
    required this.animation,
  });

  @override
  State<_KeepAliveItem> createState() => _KeepAliveItemState();
}

class _KeepAliveItemState extends State<_KeepAliveItem>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.itemBuilder(
      context,
      widget.message,
      widget.index,
      widget.animation,
    );
  }
}

class _ScrollToBottomButton extends StatelessWidget {
  final ScrollController scrollController;
  final ValueNotifier<bool> showNotifier;
  final bool reverse;

  const _ScrollToBottomButton({
    required this.scrollController,
    required this.showNotifier,
    required this.reverse,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: showNotifier,
      builder: (context, show, _) {
        if (!show) return const SizedBox.shrink();
        return Positioned(
          right: 16,
          bottom: 16,
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            elevation: 4,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () {
                if (!scrollController.hasClients) return;
                final target = reverse
                    ? 0.0
                    : scrollController.position.maxScrollExtent;
                scrollController.animateTo(
                  target,
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                );
              },
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Icon(
                  Icons.keyboard_arrow_down,
                  size: 20,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}