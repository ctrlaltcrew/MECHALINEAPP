import 'package:flutter/material.dart';
import 'package:mechaline/utils/constants.dart';
import 'package:mechaline/utils/ui_helpers.dart';

const supportEmail = 'mechalineofficalal@gmail.com';
const supportPhone = '+92 370 4062926';
const supportHours = 'Monday to Friday, 9 AM to 6 PM (Pakistan time)';

const _terms = [
  ('What MechaLine does',
      'MechaLine connects people who need vehicle repairs with independent mechanics. The mechanic, not MechaLine, does the work and is responsible for it.'),
  ('Your account',
      'Give correct details and keep your password to yourself. Mechanics must provide a valid CNIC and are checked before they can take jobs.'),
  ('Prices and payment',
      'The client and the mechanic agree on a price in the app before work starts. You pay the mechanic directly in cash when the job is done.'),
  ('Cancelling',
      'A client can cancel until the mechanic has arrived. Please cancel as early as you can.'),
  ('Fair use',
      'Don\'t post false requests or reviews, misuse other people\'s contact details, or use the app for anything illegal. We may close accounts that do.'),
  ('Contact', 'Questions about these terms: $supportEmail'),
];

const _privacy = [
  ('Information we collect',
      'Your name, email, phone number and location; your chats, photos and voice notes in the app; and, for mechanics, shop details, skills, CNIC number and CNIC photos.'),
  ('How we use it',
      'To connect clients with mechanics, show you nearby jobs or workshops, send notifications, and check who our mechanics are.'),
  ('Who can see it',
      'Clients see approved mechanics\' shop details. Your phone number and address are shown to the people you share a job or chat with, and approved mechanics can see clients who have an open request. CNIC details are seen only by you and our admins.'),
  ('Location',
      'Your location is used while the app is open, to find nearby mechanics and to tell the mechanic where to come.'),
  ('Security',
      'Data is sent encrypted and stored behind access rules. No system is completely secure.'),
  ('Your rights',
      'You can change your details in the app, and ask us to send or delete your data at $supportEmail'),
];

class InfoPage extends StatelessWidget {
  final String title;
  final List<(String, String)> sections;
  const InfoPage.terms({super.key}) : title = 'Terms and Conditions', sections = _terms;
  const InfoPage.privacy({super.key}) : title = 'Privacy Policy', sections = _privacy;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final (heading, text) in sections) ...[
              Text(heading,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text(text, style: const TextStyle(fontSize: 14, height: 1.45)),
              const SizedBox(height: 20),
            ],
          ],
        ),
      );
}

const _clientFaqs = [
  ('How do I request a mechanic?',
      'Tap "Request a Mechanic" on Home, describe the problem and send it. Nearby mechanics see it and one of them accepts with a price.'),
  ('How do I agree on a price?',
      'Open your request. You can accept the mechanic\'s price or offer another one.'),
  ('How do I pay?', 'In cash, directly to the mechanic, when the job is done.'),
  ('How do I cancel?',
      'Open your request and tap Cancel. This works until the mechanic has arrived.'),
];

const _mechanicFaqs = [
  ('How do I get jobs?',
      'Once you are approved, open requests near your shop appear on the Dashboard. Set your shop location and turn on "Available" in your profile.'),
  ('How do I accept a job?',
      'Tap "Accept Job" and enter your price. The client can agree or offer another price.'),
  ('How do I get paid?',
      'The client pays you in cash. Completing the job in the app adds it to your earnings.'),
  ('How do I get good ratings?',
      'Clients can rate you after every finished job. Being on time and clear about the price helps most.'),
];

class HelpSupportScreen extends StatelessWidget {
  final bool mechanic;
  const HelpSupportScreen({super.key, this.mechanic = false});

  @override
  Widget build(BuildContext context) {
    void open(Widget page) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.email_rounded, color: AppColors.primary),
            title: const Text('Email'),
            subtitle: const Text(supportEmail),
            onTap: () => openUri(context, Uri(scheme: 'mailto', path: supportEmail),
                failed: 'No email app found. Write to $supportEmail'),
          ),
          ListTile(
            leading: const Icon(Icons.phone_rounded, color: AppColors.primary),
            title: const Text('Phone'),
            subtitle: const Text(supportPhone),
            onTap: () => callNumber(context, supportPhone),
          ),
          const ListTile(
            leading: Icon(Icons.access_time_rounded, color: AppColors.primary),
            title: Text('Support hours'),
            subtitle: Text(supportHours),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('Common questions',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
          for (final (q, a) in mechanic ? _mechanicFaqs : _clientFaqs)
            ExpansionTile(
              title: Text(q, style: const TextStyle(fontSize: 14)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedAlignment: Alignment.centerLeft,
              children: [Text(a)],
            ),
          const Divider(),
          ListTile(
              leading: const Icon(Icons.description_outlined),
              title: const Text('Terms and Conditions'),
              onTap: () => open(const InfoPage.terms())),
          ListTile(
              leading: const Icon(Icons.privacy_tip_outlined),
              title: const Text('Privacy Policy'),
              onTap: () => open(const InfoPage.privacy())),
        ],
      ),
    );
  }
}
