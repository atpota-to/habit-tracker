// Temporary product flags. Flip a value and the UI follows — these exist so a
// surface can be shelved without ripping out its code. Keep them few and
// short-lived; a flag that outlives its "for now" should become a real setting
// or be deleted.

// Profile banner images are hidden for now (view + editor). The banner blob
// still lives on the profile record; nothing is deleted — flip to true to
// bring the banner back everywhere it renders.
export const SHOW_PROFILE_BANNER = false
