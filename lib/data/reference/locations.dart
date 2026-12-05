/// The 64 districts of Bangladesh, in Bangla.
///
/// Used by the registration form, the profile form and news matching. The
/// order is by division (geographic), not alphabetical, so a farmer scanning
/// the dropdown finds their own division as one block.
///
/// The spelling here is the lookup key for the backend's weather table, so a
/// name must not be reworded without changing `weatherService.ts` too — a
/// mismatch means "no forecast for this district" rather than a wrong one.
const List<String> kDistricts = [
  // ঢাকা বিভাগ
  'ঢাকা', 'গাজীপুর', 'কিশোরগঞ্জ', 'মানিকগঞ্জ', 'মুন্সিগঞ্জ', 'নারায়ণগঞ্জ',
  'নরসিংদী', 'ফরিদপুর', 'গোপালগঞ্জ', 'মাদারীপুর', 'রাজবাড়ী', 'শরীয়তপুর',
  'টাঙ্গাইল',
  // চট্টগ্রাম বিভাগ
  'চট্টগ্রাম', 'কক্সবাজার', 'কুমিল্লা', 'ব্রাহ্মণবাড়িয়া', 'চাঁদপুর', 'ফেনী',
  'লক্ষ্মীপুর', 'নোয়াখালী', 'বান্দরবান', 'খাগড়াছড়ি', 'রাঙ্গামাটি',
  // রাজশাহী বিভাগ
  'রাজশাহী', 'বগুড়া', 'জয়পুরহাট', 'নওগাঁ', 'নাটোর', 'চাঁপাইনবাবগঞ্জ',
  'পাবনা', 'সিরাজগঞ্জ',
  // খুলনা বিভাগ
  'খুলনা', 'বাগেরহাট', 'চুয়াডাঙ্গা', 'যশোর', 'ঝিনাইদহ', 'কুষ্টিয়া', 'মাগুরা',
  'মেহেরপুর', 'নড়াইল', 'সাতক্ষীরা',
  // বরিশাল বিভাগ
  'বরিশাল', 'বরগুনা', 'ভোলা', 'ঝালকাঠি', 'পটুয়াখালী', 'পিরোজপুর',
  // সিলেট বিভাগ
  'সিলেট', 'হবিগঞ্জ', 'মৌলভীবাজার', 'সুনামগঞ্জ',
  // রংপুর বিভাগ
  'রংপুর', 'দিনাজপুর', 'গাইবান্ধা', 'কুড়িগ্রাম', 'লালমনিরহাট', 'নীলফামারী',
  'পঞ্চগড়', 'ঠাকুরগাঁও',
  // ময়মনসিংহ বিভাগ
  'ময়মনসিংহ', 'জামালপুর', 'নেত্রকোণা', 'শেরপুর',
];
