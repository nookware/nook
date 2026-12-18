// The Nook line icons (24px grid, 1.75 stroke, square caps, mitre joins), one per category,
// as SVG data URLs inked in a single hue, and the two-tone weather icons. Both from the design system.
pragma Singleton
import Quickshell
import QtQuick

Singleton {
    readonly property var paths: ({
        terminal: '<rect x="3" y="4" width="18" height="16"/><polyline points="7,9 10,12 7,15"/><line x1="12" y1="15" x2="17" y2="15"/>',
        folder:   '<path d="M3 5h6l2 2h10v12H3z"/><line x1="3" y1="10" x2="21" y2="10"/>',
        globe:    '<circle cx="12" cy="12" r="9"/><ellipse cx="12" cy="12" rx="4" ry="9"/><line x1="3" y1="12" x2="21" y2="12"/>',
        code:     '<polyline points="8,7 3,12 8,17"/><polyline points="16,7 21,12 16,17"/><line x1="14" y1="4" x2="10" y2="20"/>',
        music:    '<path d="M9 18V5l11-2v13"/><rect x="4" y="15.5" width="5" height="5"/><rect x="15" y="13.5" width="5" height="5"/>',
        chat:     '<path d="M3 4h18v12H10l-5 4v-4H3z"/><path d="M7 8.5h10M7 12h6"/>',
        shield:   '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><polyline points="8.5,12 11,14.5 15.5,10"/>',
        settings: '<line x1="3" y1="6" x2="21" y2="6"/><line x1="3" y1="12" x2="21" y2="12"/><line x1="3" y1="18" x2="21" y2="18"/><rect x="6" y="3.5" width="4" height="5" fill="currentColor" stroke="none"/><rect x="14" y="9.5" width="4" height="5" fill="currentColor" stroke="none"/><rect x="9" y="15.5" width="4" height="5" fill="currentColor" stroke="none"/>',
        clock:    '<circle cx="12" cy="12" r="9"/><polyline points="12,7 12,12 16,14"/>',
        game:     '<rect x="2" y="7" width="20" height="11"/><line x1="7" y1="10" x2="7" y2="15"/><line x1="4.5" y1="12.5" x2="9.5" y2="12.5"/><rect x="15" y="10" width="2" height="2" fill="currentColor" stroke="none"/><rect x="17" y="13" width="2" height="2" fill="currentColor" stroke="none"/>',
        user:     '<circle cx="12" cy="8" r="4"/><path d="M4 21c0-4.5 3.5-7 8-7s8 2.5 8 7"/>',
        power:    '<path d="M6.3 6.8a8 8 0 1 0 11.4 0"/><line x1="12" y1="2.5" x2="12" y2="11"/>',
        app:      '<rect x="4" y="4" width="16" height="16"/><rect x="9" y="9" width="6" height="6" fill="currentColor" stroke="none"/>'
    })

    // the design system's weather icons (assets/Weather icons): two tones already inked, the structure in
    // muted and the part that tells the weather in its hue (sun gold, moon cream, water blue, ice and air
    // aqua, thunder orange, heat red). Names match nook-feed's "icon".
    readonly property var weatherPaths: ({
        "clear-day": '<g stroke="#ffc247"><circle cx="12" cy="12" r="4"/><line x1="19.00" y1="12.00" x2="21.50" y2="12.00"/><line x1="5.00" y1="12.00" x2="2.50" y2="12.00"/><line x1="12.00" y1="19.00" x2="12.00" y2="21.50"/><line x1="12.00" y1="5.00" x2="12.00" y2="2.50"/><line x1="16.95" y1="16.95" x2="18.72" y2="18.72"/><line x1="7.05" y1="16.95" x2="5.28" y2="18.72"/><line x1="16.95" y1="7.05" x2="18.72" y2="5.28"/><line x1="7.05" y1="7.05" x2="5.28" y2="5.28"/></g>',
        "clear-night": '<g stroke="#ffd98f"><path d="M19.5 14.5A8 8 0 1 1 9.5 4.5a6.5 6.5 0 0 0 10 10z"/></g>',
        "partly-cloudy-day": '<g stroke="#ffc247"><path d="M5.2 11.5a4 4 0 1 1 7.1-3.4"/><line x1="9" y1="2" x2="9" y2="1.5"/><line x1="3" y1="8" x2="2" y2="8"/><line x1="4.6" y1="3.6" x2="3.9" y2="2.9"/><line x1="13.4" y1="3.6" x2="14.1" y2="2.9"/></g><g stroke="#a8a8a8"><path d="M9 20h9a3.5 3.5 0 0 0 .3-7A5.2 5.2 0 0 0 8.4 14.2 2.9 2.9 0 0 0 9 20z"/></g>',
        "partly-cloudy-night": '<g stroke="#ffd98f"><path d="M13 9.5A5.5 5.5 0 1 1 7 2.8a4.3 4.3 0 0 0 6 6.7z"/></g><g stroke="#a8a8a8"><path d="M9 20h9a3.5 3.5 0 0 0 .3-7A5.2 5.2 0 0 0 8.4 14.2 2.9 2.9 0 0 0 9 20z"/></g>',
        "cloudy": '<g stroke="#a8a8a8"><path d="M7 19h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 12.5 3.3 3.3 0 0 0 7 19z"/></g>',
        "fog": '<g stroke="#a8a8a8"><line x1="4" y1="8" x2="20" y2="8"/><line x1="2" y1="12" x2="17" y2="12"/><line x1="6" y1="16" x2="22" y2="16"/><line x1="4" y1="20" x2="15" y2="20"/></g>',
        "drizzle": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g stroke="#62a5ff"><line x1="9" y1="18.5" x2="8" y2="21.0"/><line x1="15" y1="18.5" x2="14" y2="21.0"/></g>',
        "rain": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g stroke="#62a5ff"><line x1="8" y1="18" x2="7" y2="20.5"/><line x1="12" y1="19.5" x2="11" y2="22.0"/><line x1="16" y1="18" x2="15" y2="20.5"/></g>',
        "heavy-rain": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g stroke="#62a5ff"><line x1="7" y1="18" x2="6" y2="20.5"/><line x1="10.5" y1="19.5" x2="9.5" y2="22.0"/><line x1="14" y1="18" x2="13" y2="20.5"/><line x1="17.5" y1="19.5" x2="16.5" y2="22.0"/></g>',
        "thunder": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g stroke="#ff9a3c"><polyline points="13,14 10,18.5 14,18.5 11,23"/></g>',
        "snow": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g fill="#4fd8cf" stroke="none"><rect x="7" y="17.5" width="2" height="2"/><rect x="11" y="20" width="2" height="2"/><rect x="15" y="17.5" width="2" height="2"/></g>',
        "sleet": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g stroke="#62a5ff"><line x1="8" y1="18" x2="7" y2="20.5"/><line x1="16" y1="18" x2="15" y2="20.5"/></g><g fill="#4fd8cf" stroke="none"><rect x="11" y="19" width="2" height="2"/></g>',
        "hail": '<g stroke="#a8a8a8"><path d="M7 15h10.5a4 4 0 0 0 .3-8A6 6 0 0 0 6.3 8.5 3.3 3.3 0 0 0 7 15z"/></g><g fill="#4fd8cf" stroke="none"><rect x="6.5" y="17.5" width="3" height="3"/><rect x="14.5" y="17.5" width="3" height="3"/><rect x="10.5" y="20" width="3" height="3"/></g>',
        "wind": '<g stroke="#4fd8cf"><path d="M3 9h11a3 3 0 1 0-3-3"/><path d="M3 15h15a3 3 0 1 1-3 3"/><line x1="3" y1="12" x2="9" y2="12"/></g>',
        "temperature": '<g stroke="#a8a8a8"><path d="M10 14.5V4h4v10.5a4 4 0 1 1-4 0z"/></g><g fill="#ff6458" stroke="none"><rect x="11" y="9" width="2" height="8"/><circle cx="12" cy="17.5" r="2"/></g>',
        "humidity": '<g stroke="#62a5ff"><path d="M12 3l6 8.5a7 7 0 1 1-12 0z"/></g><g stroke="#a8a8a8"><line x1="9" y1="17" x2="15" y2="12"/></g>',
        "rain-chance": '<g stroke="#a8a8a8"><path d="M3 12a9 9 0 0 1 18 0z"/><path d="M12 12v7a2 2 0 0 1-4 0"/></g><g stroke="#62a5ff"><line x1="12" y1="2" x2="12" y2="3"/></g>',
        "wind-direction": '<g stroke="#a8a8a8"><circle cx="12" cy="12" r="9"/></g><g stroke="#4fd8cf"><line x1="8.5" y1="15.5" x2="15" y2="9"/><polyline points="10.5,8.5 15.5,8.5 15.5,13.5"/></g>',
        "sunrise": '<g stroke="#a8a8a8"><line x1="2" y1="19" x2="22" y2="19"/><polyline points="9,6 12,3 15,6"/></g><g stroke="#ffc247"><path d="M7 15.5a5 5 0 0 1 10 0"/><line x1="12" y1="3.5" x2="12" y2="9"/><line x1="4" y1="12" x2="2.5" y2="11"/><line x1="20" y1="12" x2="21.5" y2="11"/></g>',
        "sunset": '<g stroke="#a8a8a8"><line x1="2" y1="19" x2="22" y2="19"/><polyline points="9,6 12,9 15,6"/></g><g stroke="#ff9a3c"><path d="M7 15.5a5 5 0 0 1 10 0"/><line x1="12" y1="2.5" x2="12" y2="8.5"/><line x1="4" y1="12" x2="2.5" y2="11"/><line x1="20" y1="12" x2="21.5" y2="11"/></g>',
        "uv-index": '<g stroke="#ffc247"><circle cx="12" cy="9" r="3"/><line x1="17.00" y1="9.00" x2="18.80" y2="9.00"/><line x1="7.00" y1="9.00" x2="5.20" y2="9.00"/><line x1="12.00" y1="14.00" x2="12.00" y2="15.80"/><line x1="12.00" y1="4.00" x2="12.00" y2="2.20"/><line x1="15.54" y1="12.54" x2="16.81" y2="13.81"/><line x1="8.46" y1="12.54" x2="7.19" y2="13.81"/><line x1="15.54" y1="5.46" x2="16.81" y2="4.19"/><line x1="8.46" y1="5.46" x2="7.19" y2="4.19"/></g><g stroke="#a8a8a8"><line x1="4" y1="20" x2="20" y2="20"/></g><g fill="#ff9a3c" stroke="none"><rect x="4" y="17" width="5" height="1.6"/></g><g fill="#ff6458" stroke="none"><rect x="9.5" y="17" width="3" height="1.6"/></g>',
        "pressure": '<g stroke="#a8a8a8"><path d="M4.5 17.5a8.5 8.5 0 1 1 15 0"/></g><g stroke="#ffb14a"><line x1="12" y1="13" x2="16" y2="8.5"/></g><g fill="#ffb14a" stroke="none"><rect x="10.5" y="11.5" width="3" height="3"/></g>'
    })

    function weather(name) {
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
                  + 'stroke-width="1.75" stroke-linecap="square" stroke-linejoin="miter">'
                  + (weatherPaths[name] ?? weatherPaths.cloudy) + '</svg>';
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg);
    }

    function url(name, hue) {
        const svg = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" '
                  + 'stroke="currentColor" stroke-width="1.75" stroke-linecap="square" stroke-linejoin="miter" color="'
                  + hue + '">' + (paths[name] ?? paths.app) + '</svg>';
        return "data:image/svg+xml;utf8," + encodeURIComponent(svg.replace(/currentColor/g, hue));
    }
}
