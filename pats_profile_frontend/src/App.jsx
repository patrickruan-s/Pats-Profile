import { Routes, Route } from 'react-router-dom'
import MainLayout from './components/MainLayout'
import VisualizerPage from './components/VisualizerPage'

export default function App() {
  return (
    <Routes>
      <Route path="/" element={<MainLayout />} />
      <Route path="/visualize/:id" element={<VisualizerPage />} />
    </Routes>
  )
}
