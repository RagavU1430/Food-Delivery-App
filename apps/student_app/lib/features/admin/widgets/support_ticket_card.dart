import 'package:flutter/material.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';

/// Shared Admin & Staff card for viewing unlimited-length support tickets
/// and replying / resolving them.
class StaffSupportTicketCard extends StatelessWidget {
  const StaffSupportTicketCard({
    super.key,
    required this.ticket,
    required this.onSupportTap,
  });

  final SupportTicket ticket;
  final VoidCallback onSupportTap;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (ticket.status) {
      SupportTicketStatus.open => AppColors.warning,
      SupportTicketStatus.inProgress => AppColors.primaryDark,
      SupportTicketStatus.resolved => AppColors.success,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(
          color: ticket.status == SupportTicketStatus.open
              ? AppColors.warning.withValues(alpha: 0.45)
              : AppColors.border,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${ticket.ticketCode} • ${ticket.category}',
                  style: AppTheme.cardTitle,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                child: Text(
                  ticket.status.displayName,
                  style: AppTheme.labelSmall.copyWith(color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${ticket.userName}${ticket.userPhone.isNotEmpty ? ' • ${ticket.userPhone}' : ''}',
            style: AppTheme.caption.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SelectableText(
              ticket.message,
              style: AppTheme.body.copyWith(fontSize: 13),
            ),
          ),
          if (ticket.staffReply.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryFixed),
              ),
              child: Text(
                'Reply${ticket.handlerName.isNotEmpty ? ' (${ticket.handlerName})' : ''}: ${ticket.staffReply}',
                style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryDark,
                  side: const BorderSide(color: AppColors.primaryFixed),
                  backgroundColor: AppColors.primaryTint,
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: onSupportTap,
                icon: const Icon(Icons.support_agent_rounded, size: 16),
                label: Text(
                  ticket.status == SupportTicketStatus.resolved
                      ? 'Update Reply'
                      : 'Support / Resolve',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Modal sheet allowing Admin or Delivery Staff to respond & update ticket status.
Future<({SupportTicketStatus status, String reply})?> showStaffTicketReplySheet(
  BuildContext context, {
  required SupportTicket ticket,
}) {
  return showModalBottomSheet<({SupportTicketStatus status, String reply})>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetCtx) => _StaffTicketReplySheet(ticket: ticket),
  );
}

class _StaffTicketReplySheet extends StatefulWidget {
  const _StaffTicketReplySheet({required this.ticket});

  final SupportTicket ticket;

  @override
  State<_StaffTicketReplySheet> createState() => _StaffTicketReplySheetState();
}

class _StaffTicketReplySheetState extends State<_StaffTicketReplySheet> {
  late SupportTicketStatus _selectedStatus;
  late final TextEditingController _replyCtrl;

  @override
  void initState() {
    super.initState();
    _selectedStatus = widget.ticket.status == SupportTicketStatus.open
        ? SupportTicketStatus.inProgress
        : widget.ticket.status;
    _replyCtrl = TextEditingController(text: widget.ticket.staffReply);
  }

  @override
  void dispose() {
    _replyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ticket = widget.ticket;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        16,
        AppSpacing.screenPadding,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Support ${ticket.ticketCode}',
              style: AppTheme.sectionHeading,
            ),
            const SizedBox(height: 4),
            Text(
              '${ticket.userName}${ticket.userPhone.isNotEmpty ? ' • ${ticket.userPhone}' : ''} • ${ticket.category}',
              style: AppTheme.caption,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: SupportTicketStatus.values.map((st) {
                return ChoiceChip(
                  label: Text(st.displayName),
                  selected: _selectedStatus == st,
                  onSelected: (_) => setState(() => _selectedStatus = st),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surfaceAlt,
                  checkmarkColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                  labelStyle: AppTheme.caption.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _replyCtrl,
              minLines: 3,
              maxLines: 6,
              maxLength: null,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                labelText: 'Response to customer',
                hintText: 'Write your resolution or update...',
                alignLabelWithHint: true,
                filled: true,
                fillColor: AppColors.surfaceAlt,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Save & Notify Customer',
              icon: Icons.send_rounded,
              onPressed: () => Navigator.of(context).pop((
                status: _selectedStatus,
                reply: _replyCtrl.text.trim(),
              )),
            ),
          ],
        ),
      ),
    );
  }
}
