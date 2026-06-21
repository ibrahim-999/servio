import { useState } from 'react'

const apiUrl = import.meta.env.VITE_API_URL ?? 'http://localhost:8080'

function App() {
  const [health, setHealth] = useState('unknown')

  const checkApi = async () => {
    try {
      const res = await fetch(`${apiUrl}/health`)
      const data = await res.json()
      setHealth(data.status)
    } catch {
      setHealth('unreachable')
    }
  }

  return (
    <main>
      <h1>Servio</h1>
      <p>Multi-tenant service desk · event-sourced billing ledger</p>
      <button onClick={checkApi}>Check API health</button>
      <p>API: {health}</p>
    </main>
  )
}

export default App
