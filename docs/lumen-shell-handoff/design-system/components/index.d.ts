/** Lumen Shell components — window.Lumen. React 18, no JSX runtime needed. */
export type IconName = 'wifi' | 'bluetooth' | 'moon' | 'sun' | 'volume' | 'power' | 'settings' | 'lock' | 'camera' | 'plane' | 'battery' | 'leaf' | 'mic' | 'rotate' | 'bell' | 'search' | 'grid' | 'terminal' | 'folder' | 'file' | 'flash' | 'fingerprint' | 'chevron' | 'close';
export interface IconProps { name: IconName; size?: number; className?: string; }
export interface ButtonProps { variant?: 'primary' | 'ghost' | 'danger'; small?: boolean; disabled?: boolean; onClick?: () => void; children: React.ReactNode; }
export interface SwitchProps { checked: boolean; onChange?: (checked: boolean) => void; label: string; }
export interface OsdProps { kind?: 'volume' | 'brightness'; value?: number; }
export interface StatusBarProps { clock?: string; network?: string; battery?: number; charging?: boolean; micInUse?: boolean; }
export interface QuickToggleProps { label: string; icon?: IconName; subtitle?: string; on?: boolean; menu?: boolean; onToggle?: () => void; onMenu?: () => void; }
export interface SliderProps { icon?: IconName; label: string; value?: number; onChange?: (value: number) => void; }
export interface ControlToggle extends QuickToggleProps { id: string; onSubtitle?: string; }
export interface ControlPanelProps { toggles?: ControlToggle[]; volume?: number; brightness?: number; battery?: number; onToggle?: (id: string) => void; style?: React.CSSProperties; }
export interface NotificationAction { label: string; variant?: 'primary' | 'ghost' | 'danger'; onClick?: () => void; }
export interface NotificationProps { app?: string; title: string; body?: string; time?: string; urgency?: 'normal' | 'critical'; actions?: NotificationAction[]; banner?: boolean; onDismiss?: (() => void) | false; }
export interface NotificationPanelProps { notifications?: NotificationProps[]; dnd?: boolean; onClear?: () => void; style?: React.CSSProperties; }
export interface LauncherItem { name: string; hint?: string; glyph?: string; }
export type LauncherTab = 'apps' | 'run' | 'files';
export interface LauncherProps { tab?: LauncherTab; onTab?: (tab: LauncherTab) => void; items?: LauncherItem[]; files?: LauncherItem[]; query?: string; onPick?: (item: LauncherItem, tab: LauncherTab) => void; user?: string; history?: { cmd: string }[]; style?: React.CSSProperties; }
export interface TerminalProps { user?: string; history?: { cmd: string }[]; chips?: string[]; onRun?: (cmd: string) => void; }
export interface WallpaperProps { src?: string; }
export interface FavoriteApp { name: string; note?: string; glyph?: string; }
export interface AppRailProps { apps?: LauncherItem[]; letter?: string; frozen?: boolean; onOpen?: (app: LauncherItem) => void; onPeek?: (open: boolean) => void; style?: React.CSSProperties; }
export interface FavoritesProps { apps?: FavoriteApp[]; onOpen?: (app: FavoriteApp) => void; style?: React.CSSProperties; }
export interface LockNote { app: string; count?: number; text?: string; urgency?: 'normal' | 'critical'; }
export interface LockScreenProps { mode?: 'locked' | 'pin'; digits?: number; pinLength?: number; clock?: string; date?: string; weather?: string; notifications?: LockNote[]; onUnlock?: () => void; }
export interface ShellProps { open?: 'lock' | 'pin' | 'none' | 'launcher' | 'controls' | 'notifications'; launcherTab?: LauncherTab; wallpaper?: string; lockWallpaper?: string; favorites?: FavoriteApp[]; apps?: LauncherItem[]; rail?: boolean; railLetter?: string; railFrozen?: boolean; onOpen?: (app: FavoriteApp) => void; clock?: string; date?: string; weather?: string; battery?: number; network?: string; notifications?: NotificationProps[]; lockNotifications?: LockNote[]; launcherItems?: LauncherItem[]; query?: string; history?: { cmd: string }[]; digits?: number; osd?: OsdProps; style?: React.CSSProperties; children?: React.ReactNode; }
export declare const LockScreen: React.FC<LockScreenProps>;
export declare const Wallpaper: React.FC<WallpaperProps>;
export declare const Favorites: React.FC<FavoritesProps>;
export declare const AppRail: React.FC<AppRailProps>;
export declare const Terminal: React.FC<TerminalProps>;
export declare const Shell: React.FC<ShellProps>;
export declare const Osd: React.FC<OsdProps>;
export declare const StatusBar: React.FC<StatusBarProps>;
export declare const ControlPanel: React.FC<ControlPanelProps>;
export declare const QuickToggle: React.FC<QuickToggleProps>;
export declare const Slider: React.FC<SliderProps>;
export declare const NotificationPanel: React.FC<NotificationPanelProps>;
export declare const Notification: React.FC<NotificationProps>;
export declare const Launcher: React.FC<LauncherProps>;
export declare const Switch: React.FC<SwitchProps>;
export declare const Button: React.FC<ButtonProps>;
export declare const Icon: React.FC<IconProps>;
