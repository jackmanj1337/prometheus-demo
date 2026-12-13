/// Plain names for the format's short field names and choices.
String labelOf(String field) =>
    _labels[field] ??
    '${field[0].toUpperCase()}${field.substring(1)}'.replaceAll('_', ' ');

const _labels = {
  'id': 'ID',
  'hp': 'Health',
  'str': 'Strength',
  'mag': 'Magic',
  'def': 'Defence',
  'res': 'Resistance',
  'skl': 'Skill',
  'spd': 'Speed',
  'luk': 'Luck',
  'mov': 'Movement',
  'cost': 'Cost to enter',
  'defense': 'Defence',
  'crit': 'Critical',
  'ai': 'AI',
  'attack': 'Attacks with',
  'against': 'Against weapon',
};
