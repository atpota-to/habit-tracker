import SkyKicker from './SkyKicker.jsx'

// The sky-header greeting block: the mono date/phase kicker plus one light
// humanist sentence that answers a question ("4 of 6 kept. Water's short." /
// "Your people kept going."). Sits DIRECTLY on the sky (contract rule 1) at
// the top of a tab — it replaces the old page-title h1 on tabs that adopt it.
// Emphasize part of the sentence with <b>.
export default function PageGreeting({ children, className = '' }) {
  return (
    <header className={`page-greeting${className ? ` ${className}` : ''}`}>
      <SkyKicker />
      <h1 className="page-greeting-line">{children}</h1>
    </header>
  )
}
