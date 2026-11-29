"""The browser oracle executes only the exact checksum-pinned filter function."""
import importlib.util
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('findings_filter_oracle', ROOT / 'script/findings_filter_oracle.py')
oracle = importlib.util.module_from_spec(spec)
spec.loader.exec_module(oracle)


class FindingFilterOracleTests(unittest.TestCase):
    def test_source_mismatch_refused_before_any_node_execution(self):
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'api.ts'; source.write_text('throw new Error("must never run")')
            with patch.object(oracle.subprocess, 'run') as run:
                with self.assertRaises(RuntimeError):
                    oracle.execute(source, [])
                run.assert_not_called()

    def test_checked_in_function_cases_reexecute_without_network_or_full_checkout(self):
        import json
        fixture = json.loads((ROOT / 'Tests/NetworkPNTRCoreTests/Fixtures/findings-browser-filters.json').read_text())
        self.assertEqual(oracle.execute_function(fixture['source_function'], fixture['cases']), fixture['cases'])
        repository = ROOT.parent / 'artex-local/source'
        if (repository / '.git').exists():
            result = subprocess.run(
                ['git', '-C', str(repository), 'show', f'{oracle.BASELINE}:web/src/lib/api.ts'],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=10, check=True)
            with tempfile.TemporaryDirectory() as directory:
                source = Path(directory) / 'api.ts'
                source.write_bytes(result.stdout)
                self.assertEqual(oracle.execute(source, fixture['cases']), fixture['cases'])
        with patch.object(oracle.subprocess, 'run') as run:
            with self.assertRaises(RuntimeError):
                oracle.execute_function(fixture['source_function'] + 'throw new Error("refuse");', [])
            run.assert_not_called()
