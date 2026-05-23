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
  static final _completedAnimation = AlwaysStoppedAnimation(1.0);

  final _showScrollToBottom = ValueNotifier<bool>(false);

  @override
  void initState() {
    super.initState();
    _chatController = context.read<ChatController>();
    _messages = List.of(_chatController.messages);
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
    }
    if (mounted) setState(() {});
  }

  void _onScroll() {
    if (!widget.scrollController.hasClients) return;
    final maxScroll = widget.scrollController.position.maxScrollExtent;
    final offset = widget.scrollController.offset;
    _showScrollToBottom.value = offset < maxScroll - 50;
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
        CustomScrollView(
          controller: widget.scrollController,
          cacheExtent: 800,
          physics: widget.physics,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.only(top: 8, bottom: 20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  _buildItem,
                  childCount: _messages.length,
                ),
              ),
            ),
          ],
        ),
        _ScrollToBottomButton(
          scrollController: widget.scrollController,
          showNotifier: _showScrollToBottom,
        ),
      ],
    );
  }

  Widget _buildItem(BuildContext context, int index) {
    final message = _messages[index];
    return _KeepAliveItem(
      key: ValueKey(message.id),
      index: index,
      message: message,
      itemBuilder: widget.itemBuilder,
      animation: _completedAnimation,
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

  const _ScrollToBottomButton({
    required this.scrollController,
    required this.showNotifier,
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
              onTap: () => scrollController.animateTo(
                scrollController.position.maxScrollExtent,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              ),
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
