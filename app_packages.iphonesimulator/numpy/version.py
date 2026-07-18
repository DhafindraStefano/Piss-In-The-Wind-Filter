
"""
Module to expose more detailed version info for the installed `numpy`
"""
version = "2.5.0.post1"
__version__ = version
full_version = version

git_revision = "54dce2b2de5b673c580bc9f8adb8ca68a639abc1"
release = 'dev' not in version and '+' not in version
short_version = version.split("+")[0]
