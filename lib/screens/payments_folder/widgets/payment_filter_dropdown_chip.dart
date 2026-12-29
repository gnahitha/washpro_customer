import 'package:flutter/material.dart';

class PaymentFilterOption {
  final String value;
  final String label;

  const PaymentFilterOption({required this.value, required this.label});
}

class PaymentFilterDropdownChip extends StatelessWidget {
  final String prefix;
  final String value;
  final List<PaymentFilterOption> options;
  final ValueChanged<String> onChanged;
  final double width;
  final double height;

  const PaymentFilterDropdownChip({
    super.key,
    required this.prefix,
    required this.value,
    required this.options,
    required this.onChanged,
    this.width = 165,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    final selected = options.firstWhere(
      (o) => o.value == value,
      orElse: () => options.first,
    );

    return SizedBox(
      width: width,
      height: height,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFE3E6EA)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: selected.value,
            isExpanded: true,
            isDense: true,
            icon: const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: Color(0xFF8E8E93),
            ),
            style: const TextStyle(
              color: Color(0xFF8E8E93),
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
            borderRadius: BorderRadius.circular(12),
            dropdownColor: Colors.white,
            onChanged: (newValue) {
              if (newValue != null) {
                onChanged(newValue);
              }
            },
            items: options
                .map(
                  (option) => DropdownMenuItem<String>(
                    value: option.value,
                    child: Text(
                      '$prefix: ${option.label}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }
}

class PaymentFilterToggleChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final double width;
  final double height;

  const PaymentFilterToggleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.width = 165,
    this.height = 52,
  });

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF2AABEE);
    const textSecondary = Color(0xFF8E8E93);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        width: width,
        height: height,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? blue.withValues(alpha: 0.10) : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? blue : const Color(0xFFE3E6EA),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check_rounded, size: 16, color: blue),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? blue : textSecondary,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
