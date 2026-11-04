import { useState } from 'react'
import { useLocation } from 'react-router-dom'
import Sidebar from './Sidebar'
import AboutSection from './AboutSection'
import ResumeSection from './ResumeSection'
import ArtGallery from './ArtGallery'
import MusicPlayer from './MusicPlayer'
import PokedexSection from './PokedexSection'
import ChatBot from './ChatBot'

const TABS = [
  { id: 'about', label: 'About' },
  { id: 'resume', label: 'Resume' },
  { id: 'art', label: 'Art' },
  { id: 'music', label: 'Music' },
  { id: 'pokedex', label: 'Pokédex' },
  { id: 'chatbot', label: 'Chat' }
]

export default function MainLayout() {
  const location = useLocation()
  const [activeTab, setActiveTab] = useState(location.state?.tab || 'about')

  return (
    <div className="min-h-screen bg-gray-50 flex flex-col">
      <header className="header-gradient px-4 md:px-8 py-5 flex items-center gap-4">
        <div>
          <h1 className="gradient-text text-2xl md:text-3xl font-bold leading-tight tracking-tight">
            Patrick&apos;s Profile
          </h1>
          <p className="text-xs md:text-sm text-white/70 mt-1">Developer · Artist · Musician</p>
        </div>
      </header>

      <div className="flex flex-1">
        <Sidebar />

        <main className="flex-1 flex flex-col min-w-0">
          <nav className="bg-white border-b border-gray-200 px-2 md:px-8 overflow-x-auto">
            <div className="flex">
              {TABS.map((tab) => (
                <button
                  key={tab.id}
                  onClick={() => setActiveTab(tab.id)}
                  className={[
                    'px-4 md:px-5 py-3 md:py-4 text-sm font-medium border-b-2 -mb-px transition-colors whitespace-nowrap',
                    activeTab === tab.id
                      ? 'border-gray-900 text-gray-900'
                      : 'border-transparent text-gray-500 hover:text-gray-700 hover:border-gray-300',
                  ].join(' ')}
                >
                  {tab.label}
                </button>
              ))}
            </div>
          </nav>

          <div className="flex-1 p-4 md:p-8 pb-24 md:pb-8 bg-white">
            {activeTab === 'about' && <AboutSection />}
            {activeTab === 'resume' && <ResumeSection />}
            {activeTab === 'art' && <ArtGallery />}
            {activeTab === 'music' && <MusicPlayer />}
            {activeTab === 'pokedex' && <PokedexSection />}
            {activeTab === 'chatbot' && <ChatBot />}
          </div>
        </main>
      </div>
    </div>
  )
}
