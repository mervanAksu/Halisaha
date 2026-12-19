/** Photo labels shown to players (venues.photo_labels). Keys match the database and the mobile app. */
export const PHOTO_LABEL_KEYS = ['exterior', 'pitch', 'locker_room', 'shower', 'cafe', 'parking', 'other'] as const;

export const PHOTO_LABEL_TEXT: Record<string, string> = {
  exterior: 'Dış görünüm',
  pitch: 'Saha',
  locker_room: 'Soyunma odası',
  shower: 'Duş',
  cafe: 'Kafeterya',
  parking: 'Otopark',
  other: 'Diğer',
};
