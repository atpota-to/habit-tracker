import React from 'react'
import ReactDOM from 'react-dom/client'
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom'
import App from './App.jsx'
import { initTheme } from './utils/theme.js'
import { initHand } from './utils/hand.js'

initTheme()
initHand()

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <BrowserRouter>
      <Routes>
        {/* The BFF redirects back to "/" with ?session=&did=, which useAuth
            consumes on init. Tabs: trackers · challenges · profile. */}
        <Route path="/" element={<App page="trackers" />} />
        <Route path="/challenges" element={<App page="challenges" />} />
        <Route path="/profile" element={<App page="profile" />} />
        <Route path="/feed" element={<Navigate to="/profile" replace />} />
        <Route path="/settings" element={<App page="settings" />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Routes>
    </BrowserRouter>
  </React.StrictMode>,
)
