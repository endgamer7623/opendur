import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:opendur/core/constants/app_text_styles.dart';
import 'package:opendur/core/utils/app_date_utils.dart';
import 'package:opendur/features/ai_assistant/domain/chat_message_model.dart';
import '../dur_theme.dart';
import 'action_card.dart';
import 'dur_avatar.dart';

class MessageBubble extends StatelessWidget {
  final ChatMessageModel message;

  const MessageBubble({super.key, required this.message});

  bool get isUser => message.role == ChatRole.user;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isUser) ...[
            const DurAvatar(size: 30),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // ── Main bubble ──────────────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isUser
                        ? durAccent.withValues(alpha: 0.15)
                        : durSurface,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: Radius.circular(isUser ? 16 : 4),
                      bottomRight: Radius.circular(isUser ? 4 : 16),
                    ),
                    border: Border.all(
                      color: isUser
                          ? durAccent.withValues(alpha: 0.3)
                          : durBorder,
                    ),
                  ),
                  child: isUser
                      ? Text(
                          message.content,
                          style: AppTextStyles.bodyMedium
                              .copyWith(color: Colors.white),
                        )
                      : MarkdownBody(
                          data: message.content,
                          styleSheet: MarkdownStyleSheet(
                            p: AppTextStyles.bodyMedium
                                .copyWith(color: Colors.white),
                            strong: AppTextStyles.bodyMedium.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700),
                            em: AppTextStyles.bodyMedium.copyWith(
                                color: Colors.white,
                                fontStyle: FontStyle.italic),
                            h1: AppTextStyles.headlineLarge
                                .copyWith(color: Colors.white),
                            h2: AppTextStyles.headlineMedium
                                .copyWith(color: Colors.white),
                            h3: AppTextStyles.headlineSmall
                                .copyWith(color: Colors.white),
                            listBullet: AppTextStyles.bodyMedium
                                .copyWith(color: Colors.white),
                            blockquoteDecoration: BoxDecoration(
                              color: durAccent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(4),
                              border: Border(
                                left: BorderSide(
                                  color: durAccent.withValues(alpha: 0.5),
                                  width: 3,
                                ),
                              ),
                            ),
                            code: AppTextStyles.bodySmall.copyWith(
                              color: Colors.white70,
                              fontFamily: 'monospace',
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.08),
                            ),
                            codeblockDecoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.06),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          shrinkWrap: true,
                          softLineBreak: true,
                        ),
                ),

                // ── Action cards (accountant decisions) ──────────────────
                if (!isUser && message.actions.isNotEmpty)
                  ...message.actions.map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: ActionCard(action: a),
                    ),
                  ),

                const SizedBox(height: 4),
                Text(
                  AppDateUtils.relativeDay(message.timestamp),
                  style: AppTextStyles.labelSmall
                      .copyWith(color: Colors.white38),
                ),
              ],
            ),
          ),
          if (isUser) const SizedBox(width: 8),
        ],
      ),
    );
  }
}
