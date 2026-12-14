import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('TED Speaking Coach')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daily Speaking Challenge',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Practice speaking with AI-generated lessons from TED Talks.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => context.push('/daily-lesson'),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start Today’s Lesson'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.record_voice_over),
            title: const Text('TED Talks Speaking Practice'),
            subtitle: const Text(
              'Latest talks grouped by month — listen, record, compare',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/ted-talks'),
          ),
          ListTile(
            leading: const Icon(Icons.business_center),
            title: const Text('Office Speaking Practice'),
            subtitle: const Text(
              'Engineering, Chip Design, AI & Computer Science dialogues',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/office-practice'),
          ),
          ListTile(
            leading: const Icon(Icons.explore),
            title: const Text('Browse TED Topics'),
            subtitle: const Text('Science, Psychology, Leadership & more'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/topics'),
          ),
          ListTile(
            leading: const Icon(Icons.mic),
            title: const Text('Free Speaking Practice'),
            subtitle: const Text(
              'Record & get instant CEFR pronunciation feedback',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/speech'),
          ),
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('Progress & Profile'),
            subtitle: const Text(
              'Track streaks, vocabulary & speaking minutes',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/profile'),
          ),
        ],
      ),
    );
  }
}
