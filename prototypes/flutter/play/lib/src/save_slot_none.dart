import 'save_slot.dart';

/// The desktop app keeps no battles. Milestone 0 asks for that on phones only.
SaveSlot openSaveSlot() => const NoSaveSlot();
