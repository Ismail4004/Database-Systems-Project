import React from 'react';
import ReactDOM from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import '@picocss/pico/css/pico.min.css';   // classless styling: plain tables, forms and buttons look clean
import './app.css';
import App from './App.jsx';
import { RoleProvider } from './RoleContext.jsx';

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <BrowserRouter>
      <RoleProvider>
        <App />
      </RoleProvider>
    </BrowserRouter>
  </React.StrictMode>,
);
