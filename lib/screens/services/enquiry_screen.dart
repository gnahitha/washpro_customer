import 'package:flutter/material.dart';
import '../../widgets/rich_scaffold.dart';
import 'package:flutter/services.dart';

class EnquiryScreen extends StatelessWidget {
  const EnquiryScreen({super.key});

  static const Color _darkBlue = Color(0xFF1A237E); // ignore: unused_field

  @override
  Widget build(BuildContext context) {
    return RichScaffold(
      body: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildContactCard(
                    icon: Icons.phone,
                    title: 'Call Us',
                    subtitle: '7780598271',
                    color: const Color(0xFF4CAF50),
                    onTap: () => _launchUrl('tel:+917780598271'),
                  ),
                  const SizedBox(height: 12),
                  _buildContactCard(
                    icon: Icons.email,
                    title: 'Email Us',
                    subtitle: 'customerregistration@washpro.com',
                    color: const Color(0xFF2196F3),
                    onTap: () =>
                        _launchUrl('mailto:customerregistration@washpro.com'),
                  ),
                  const SizedBox(height: 12),
                  _buildContactCard(
                    icon: Icons.chat,
                    title: 'WhatsApp',
                    subtitle: 'Chat with us',
                    color: const Color(0xFF25D366),
                    onTap: () => _launchUrl('https://wa.me/917780598271'),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'FAQ',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildFaqItem(
                    'How do I schedule a wash?',
                    'Go to the home screen and tap on "Schedule Wash" or use the Schedule tab to book a regular wash service.',
                  ),
                  _buildFaqItem(
                    'What payment methods do you accept?',
                    'We accept cash, credit/debit cards, and online payments.',
                  ),
                  _buildFaqItem(
                    'Can I cancel a booking?',
                    'Yes, you can cancel a booking from the My Bookings screen before the wash starts.',
                  ),
                  _buildFaqItem(
                    'How do I add a vehicle?',
                    'Go to your Profile and tap "Add Vehicle" to register a new vehicle.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A237E), Color(0xFF283593), Color(0xFF3949AB)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Row(
            children: [
              GestureDetector(
                onTap: () => Navigator.pop(context),
                child: const Icon(
                  Icons.arrow_back_ios,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Text(
                'Help & Support',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContactCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 24),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF999999),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, color: Colors.grey[300], size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildFaqItem(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ExpansionTile(
        title: Text(
          question,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF1A1A2E),
          ),
        ),
        childrenPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 0,
        ),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              answer,
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFF666666),
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _launchUrl(String url) async {
    // Copy to clipboard as fallback
    await Clipboard.setData(ClipboardData(text: url));
  }
}
