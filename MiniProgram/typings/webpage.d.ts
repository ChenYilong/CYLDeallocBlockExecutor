import type { LifecycleEvent } from './types';
import type { LifecycleRegistry } from './registry';

/** Why a `WebPage` was left. */
export declare const WebPageLeaveReason: {
    /** Another page started to load. */
    readonly navigation: 'navigation';
    /** The same address started to load again: a reload, or a link to the address the page already shows. */
    readonly reload: 'reload';
    /** The web view was destroyed (the page's `onUnload`). */
    readonly destroyed: 'destroyed';
};
export type WebPageLeaveReasonValue = (typeof WebPageLeaveReason)[keyof typeof WebPageLeaveReason];
/** Why the main document of a page failed to load. */
export interface WebPageError {
    code: number;
    description?: string;
    url?: string;
}
/** The name of the scope every page has: `document`. */
export declare const WEB_PAGE_DOCUMENT: 'document';
/** A scope of the JavaScript side of a page: what is registered on it is released when the scope ends. */
export declare class WebPageScope {
    readonly page: WebPage;
    readonly name: string;
    readonly registry: LifecycleRegistry;
    get isEnded(): boolean;
    get cleanupCount(): number;
    /** Runs once when the scope ends; with a `key` it replaces the cleanup added before under that key. On an ended scope it runs at once and returns 0. */
    addCleanup(cleanup: () => void, key?: string): number;
    cancelCleanup(target: { identifier: number } | { key: string }): boolean;
}
/** One page shown in a web view: the owner object of the page. */
export declare class WebPage {
    readonly index: number;
    readonly registry: LifecycleRegistry;
    readonly document: WebPageScope;
    url: string | undefined;
    isReload: boolean;
    isStarted: boolean;
    isCommitted: boolean;
    isFinished: boolean;
    error: WebPageError | undefined;
    leaveReason: WebPageLeaveReasonValue | undefined;
    get isFailed(): boolean;
    get isLeft(): boolean;
    get openScopeNames(): string[];
    scope(name: string): WebPageScope;
    endScope(name: string): boolean;
}
/** The web page events, in the order a page goes through them. */
export declare const webPageEvents: readonly LifecycleEvent[];
/** The lifecycle of the pages of one web view. */
export declare class WebPageController {
    constructor(host?: object);
    readonly registry: LifecycleRegistry;
    readonly currentPage: WebPage;
    get isDestroyed(): boolean;
    pageStarted(url?: string): WebPage | undefined;
    pageCommitted(url?: string): boolean;
    pageFinished(): boolean;
    pageFailed(url?: string, errorCode?: number, description?: string, isMainFrame?: boolean): boolean;
    historyUpdated(url?: string, isReload?: boolean): void;
    destroy(): void;
}
