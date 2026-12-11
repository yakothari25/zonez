const intents = ['Chat', 'Coffee', 'Play a game', 'Work buddy', 'Networking', 'Explore the city'];

const allInterests = [
  'Chess', 'Coffee', 'Books', 'Startups', 'Cricket', 'Football', 'Badminton', 'Running',
  'Board games', 'Gaming', 'Anime', 'Movies', 'Music', 'Photography', 'Travel', 'Trekking',
  'Cooking', 'Design', 'Stand-up comedy',
];

const radiusPresets = [100, 200, 500, 1000, 2000];

const reportReasons = [
  'Flirting or dating', 'Fake profile', 'Harassment or threats', 'Made me feel unsafe', 'Spam or selling', 'Something else',
];

const cities = ['Mumbai', 'Nagpur'];

String radiusLabel(int m) =>
    m >= 1000 ? '${(m / 1000).toStringAsFixed(m % 1000 == 0 ? 0 : 1)} km' : '$m m';
