# Independent button activation

MRButton's former process-wide 250ms gate discarded the first tap on a distinct
control immediately after another control ran, although touch-begin audio still
played. Cooldown now belongs to the button instance and uses monotonic uptime.
The same control retains its existing250ms accidental-double-tap guard; modal
ownership, capture, drag cancellation and callback scheduling are unchanged.
Legacy class timing helpers remain for source/API compatibility.

Native iOS ButtonActivationTests reproduced distinct-control failures before
and pass after for both touch-begin and touch-end callbacks. Same-control rapid
taps remain single activation; a later tap works. Seven NativeInputTests and the
production modal predicate regression also pass. Gnomes' electric-sconce Place
review covers the actual placement callback after another button's activation.

November 25: held press geometry is captured before shrink feedback. Move/end
hit tests retain that local size/scale while following the parent transform;
custom hitTest implementations and ordinary eligibility checks remain. Native
held stationary edge/center taps cover content and override bounds; real drags,
disabling, hidden parents, cancellation and existing cooldowns remain tested.
The copied Gnomes icebox and other object Place controls reproduced the failure
with zero callbacks before this fix.
