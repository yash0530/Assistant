from backend.models import ScanType
from backend.scanner.app_leftovers import AppLeftoversScanner
from backend.scanner.applications import ApplicationsScanner
from backend.scanner.base import BaseScanner, ScanCancelled
from backend.scanner.caches import CachesScanner
from backend.scanner.downloads import DownloadsScanner
from backend.scanner.large_files import LargeFilesScanner
from backend.scanner.project_clutter import ProjectClutterScanner
from backend.scanner.user_home import HomeBreakdownScanner

SCANNERS: dict[ScanType, type[BaseScanner]] = {
    ScanType.LARGE_FILES: LargeFilesScanner,
    ScanType.CACHES: CachesScanner,
    ScanType.APP_LEFTOVERS: AppLeftoversScanner,
    ScanType.DOWNLOADS: DownloadsScanner,
    ScanType.APPLICATIONS: ApplicationsScanner,
    ScanType.PROJECT_CLUTTER: ProjectClutterScanner,
    ScanType.HOME_BREAKDOWN: HomeBreakdownScanner,
}

__all__ = ["SCANNERS", "BaseScanner", "ScanCancelled"]
