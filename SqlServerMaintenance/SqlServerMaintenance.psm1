param(
	[Parameter(
		Mandatory = $false
	)]
	[ValidateSet($null, 'Interactive', 'NonInteractive')]
	[string]$Mode
)

Set-StrictMode -Version Latest

#Region Enumerations
enum BackupType {
	full
	diff
	log
}

enum DbMailSensitivity {
	Normal
	Personal
	Private
	Confidential
}

enum IndexEvalMethod {
	Fragmentation
	PageSpaceUsed
}

enum LogFileHistory {
	AgentJobOutput
	Dump
	ExtendedEvent
	Trace
}

enum LogHistory {
	AgentJob
	Backup
	DatabaseMail
	LogShipping
	MaintenancePlan
	MultiServerAdministration
	PolicyBasedManagement
}

enum LSOperation {
	Backup
	Copy
	Restore
}

enum SqlServerMaintenanceSetting {
	SmtpSettings
	EmailNotification
	AdminDatabase
	Statistics
	Tests
	SqlAgentAlerts
}
#EndRegion

#Region Classes
class ModuleArgumentCompleter : System.Management.Automation.IArgumentCompleter {
	[System.Collections.Generic.IEnumerable[System.Management.Automation.CompletionResult]] CompleteArgument (
		[string]$CommandName,
		[string]$ParameterName,
		[string]$WordToComplete,
		[System.Management.Automation.Language.CommandAst]$CommandAst,
		[System.Collections.IDictionary]$FakeBoundParameters
	) {
		$ParameterValueList = $null

		switch ($ParameterName) {
			'StatisticsName' {
				$ParameterValueList = $Script:PSMConfig.SelectNodes('//Config/AdminDatabase/Statistics/*').Get_Name()
			}
			'TestName' {
				$ParameterValueList = $Script:PSMConfig.SelectNodes('//Config/AdminDatabase/Tests/*').Get_Name()
			}
			'TimeZoneId' {
				$SystemTimeZones = [System.TimeZoneInfo]::GetSystemTimeZones()

				$ParameterValueList = $SystemTimeZones.Id
			}
			Default {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Unknown argument completer.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ParameterName
				)
			}
		}

		$SelectedParameters = $ParameterValueList.where({ $_ -like "$WordToComplete*" }) | Sort-Object

		$CompletionResultList = [System.Collections.Generic.List[System.Management.Automation.CompletionResult]]::New()

		foreach ($Parameter in $SelectedParameters) {
			if ($Parameter -match '\s|''') {
				$CompletionText = [string]::Format("'{0}'", $($Parameter.Replace("'", "''")))
			} else {
				$CompletionText = $Parameter
			}

			$ListItemText = $Parameter
			$ResultType = [System.Management.Automation.CompletionResultType]::ParameterValue
			$ToolTip = $Parameter

			$CompletionResultList.Add([System.Management.Automation.CompletionResult]::New($CompletionText, $ListItemText, $ResultType, $ToolTip))
		}

		return $CompletionResultList
	}
}

class TransformPath : System.Management.Automation.ArgumentTransformationAttribute {
	[object]Transform([System.Management.Automation.EngineIntrinsics]$EngineIntrinsics, [object]$InputData) {
		if ([System.IO.Path]::IsPathRooted($InputData)) {
			return $InputData
		} else {
			return [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($PWD.Path, $InputData))
		}

		throw [System.InvalidOperationException]::New('Unexpected error.')
	}
}

class ValidateInterval : System.Management.Automation.ValidateArgumentsAttribute {
	[object]$LowerBound
	[object]$UpperBound
	[bool]$IncludeLowerBound
	[bool]$IncludeUpperBound

	ValidateInterval([object]$LowerBound, [object]$UpperBound, [bool]$IncludeLowerBound, [bool]$IncludeUpperBound) {
		$this.LowerBound = $LowerBound
		$this.UpperBound = $UpperBound
		$this.IncludeLowerBound = $IncludeLowerBound
		$this.IncludeUpperBound = $IncludeUpperBound
	}

	[void]Validate([object]$ArgumentValue, [System.Management.Automation.EngineIntrinsics]$EngineIntrinsics) {
		[string]$ErrorFormatTemplate = 'The {0} argument is {2} the {3} allowed range of {1}. Supply an argument that is {4} {1} and then try the command again.'

		if (-not $this.IncludeLowerBound -and -not $this.IncludeUpperBound) {
			if ($ArgumentValue -le $this.LowerBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.LowerBound, 'less than or equal to', 'minimum', 'greater than')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}

			if ($ArgumentValue -ge $this.UpperBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.UpperBound, 'greater than or equal to', 'maximum', 'less than')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}
		}

		if (-not $this.IncludeLowerBound -and $this.IncludeUpperBound) {
			if ($ArgumentValue -le $this.LowerBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.LowerBound, 'less than or equal to', 'minimum', 'greater than')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}

			if ($ArgumentValue -gt $this.UpperBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.UpperBound, 'greater than', 'maximum', 'less than or equal to')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}
		}

		if ($this.IncludeLowerBound -and -not $this.IncludeUpperBound) {
			if ($ArgumentValue -lt $this.LowerBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.LowerBound, 'less than', 'minimum', 'greater than or equal to')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}

			if ($ArgumentValue -ge $this.UpperBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.UpperBound, 'greater than or equal to', 'maximum', 'less than')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}
		}

		if ($this.IncludeLowerBound -and $this.IncludeUpperBound) {
			if ($ArgumentValue -lt $this.LowerBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.LowerBound, 'less than', 'minimum', 'greater than or equal to')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}

			if ($ArgumentValue -gt $this.UpperBound) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New([string]::Format($ErrorFormatTemplate, $ArgumentValue, $this.UpperBound, 'greater than', 'maximum', 'less than or equal to')),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$ArgumentValue
				)
			}
		}
	}
}

class ValidatePathExists : System.Management.Automation.ValidateArgumentsAttribute {
	[string]$PathType = 'Any'

	ValidatePathExists([string]$PathType) {
		$this.PathType = $PathType
	}

	[void]Validate([object]$Path, [System.Management.Automation.EngineIntrinsics]$EngineIntrinsics) {
		if([string]::IsNullOrWhiteSpace($Path)) {
			throw [System.ArgumentNullException]::New()
		}

		if(-not (Test-Path -Path $Path -PathType $this.PathType)) {
			switch ($this.PathType) {
				'Container' {
					throw [System.IO.DirectoryNotFoundException]::New()
				}
				'Leaf' {
					throw [System.IO.FileNotFoundException]::New()
				}
				Default {
					throw [System.InvalidOperationException]::New('An unexpected error has occurred.')
				}
			}
		}
	}
}
#EndRegion

#Region Type Definitions
$TypeDefinition = @'
using System;
using System.Collections.Generic;
using System.Security;
using System.Security.Cryptography;
using System.Text.RegularExpressions;

public class RandomPassword
{
	public string Prop { get; internal set; }

	public static SecureString Generate(int MinPasswordLength, int MaxPasswordLength)
	{
		return Generate(MinPasswordLength, MaxPasswordLength, false);
	}

	public static SecureString Generate(int MinPasswordLength, int MaxPasswordLength, bool AlphaNumericOnly)
	{
		if (MinPasswordLength < 16 || MaxPasswordLength > 128 || MinPasswordLength > MaxPasswordLength)
		{
			throw new RandomPassword.InvalidLength("Invalid password length input.");
		}

		List<char> CharacterSet = new List<char>();

		for (int a = 33; a <= 126; a++)
		{
			char Character = Convert.ToChar(a);

			if (AlphaNumericOnly)
			{
				if (Char.IsPunctuation(Character) || Char.IsSymbol(Character))
				{
					continue;
				}
			}

			CharacterSet.Add(Character);
		}

		int PasswordLength = MinPasswordLength;

		if (MinPasswordLength != MaxPasswordLength)
		{
			// GetInt32 not available in Dot NET 4.5
			// PasswordLength = RandomNumberGenerator.GetInt32(MinPasswordLength, MaxPasswordLength);
			PasswordLength = RandomInt32(MinPasswordLength, MaxPasswordLength);
		}

		SecureString Password = new SecureString();

		do
		{
			Password = new SecureString();

			/*
			// GetString not available in Dot NET 4.5
			foreach (char Character in RandomNumberGenerator.GetString(CharacterSet.ToArray(), PasswordLength))
			{
				Password.AppendChar(Character);
			}
			*/

			for (int c = 0; c < PasswordLength; c++)
			{
				Password.AppendChar(CharacterSet[RandomInt32(0,  CharacterSet.Count - 1)]);
			}
		} while (!TestPassword(Password));

		return Password;
	}

	private static int RandomInt32(int fromInclusive, int toExclusive)
	{
		if (fromInclusive >= toExclusive)
		{
			throw new RandomPassword.InvalidLength("Invalid range.");
		}

		byte[] ByteArray = new byte[4];

		RandomNumberGenerator.Create().GetBytes(ByteArray);

		int a = Math.Abs(BitConverter.ToInt32(ByteArray, 0)) % (toExclusive - fromInclusive) + fromInclusive;

		return a;
	}

	private static bool TestPassword(SecureString Password)
	{
		string PasswordRegEx = @"(?-i)(?=.{16,128})((?=.*\d)(?=.*[a-z])(?=.*[A-Z])|(?=.*\d)(?=.*[a-zA-Z])(?=.*[^a-zA-Z0-9])|(?=.*[a-z])(?=.*[A-Z])(?=.*[^a-zA-Z0-9])).*";

		return Regex.IsMatch(new System.Net.NetworkCredential(string.Empty, Password).Password, PasswordRegEx);
	}

	[Serializable]
	public class InvalidLength : Exception
	{
		public InvalidLength() : base() { }
		public InvalidLength(string message) : base(message) { }
		public InvalidLength(string message, Exception inner) : base(message, inner) { }
	}
}
'@

Add-Type -TypeDefinition $TypeDefinition

$TypeDefinition = @'
using System;

namespace Regression
{
	// https://www.mssqltips.com/sqlservertip/8176/regression-analysis-in-sql/?utm_source=rss&utm_medium=rss&utm_campaign=regression-analysis-in-sql
	public class Linear
	{
		public double Slope { get; private set; }
		public double YIntercept { get; private set; }
		public double rSquared { get; private set; }
		public double MeanAbsoluteError { get; private set; }
		public double RootMeanSquaredError { get; private set; }

		public Linear(double[] X, double[] Y)
		{
			if (X.Length != Y.Length)
			{
				throw new Regression.LengthMismatch("Input values should be with the same length.");
			}

			double SumOfX = 0;
			double SumOfY = 0;
			double SumOfXSq = 0;
			double SumOfYSq = 0;
			double SumCoDeviates = 0;

			int SampleCount = X.Length;

			for (var i = 0; i < SampleCount; i++)
			{
				SumOfX += X[i];
				SumOfY += Y[i];
				SumOfXSq += X[i] * X[i];
				SumOfYSq += Y[i] * Y[i];
				SumCoDeviates += X[i] * Y[i];
			}

			double ssX = SumOfXSq - ((SumOfX * SumOfX) / SampleCount);

			double rNumerator = (SampleCount * SumCoDeviates) - (SumOfX * SumOfY);
			double rDenominator = (SampleCount * SumOfXSq - (SumOfX * SumOfX)) * (SampleCount * SumOfYSq - (SumOfY * SumOfY));
			double sCo = SumCoDeviates - ((SumOfX * SumOfY) / SampleCount);

			double MeanX = SumOfX / SampleCount;
			double MeanY = SumOfY / SampleCount;
			double dblR = rNumerator / Math.Sqrt(rDenominator);

			this.Slope = sCo / ssX;
			this.YIntercept = MeanY - ((sCo / ssX) * MeanX);
			this.rSquared = dblR * dblR;

			double MAEDenominator = 0;
			double RMSEDenominatorSquared = 0;

			for (var i = 0; i < SampleCount; i++)
			{
				MAEDenominator += Math.Abs(Y[i] - (this.YIntercept + this.Slope * X[i]));
				RMSEDenominatorSquared += Math.Pow(Y[i] - (this.YIntercept + this.Slope * X[i]), 2);
			}

			this.MeanAbsoluteError = MAEDenominator / SampleCount;
			this.RootMeanSquaredError = Math.Sqrt(RMSEDenominatorSquared / SampleCount);
		}

		public double CalculatePrediction(double x)
		{
			return (this.Slope * x) + this.YIntercept;
		}
	}

	public class ExponentialCurveFit
	{
		public double a { get; private set; }
		public double b { get; private set; }
		public double rSquared { get; private set; }
		public double MeanAbsoluteError { get; private set; }
		public double RootMeanSquaredError { get; private set; }

		public ExponentialCurveFit(double[] X, double[] Y)
		{
			if (X.Length != Y.Length)
			{
				throw new Regression.LengthMismatch("Input values should be with the same length.");
			}

			double SumOfX = 0;
			double SumOfXSquared = 0;
			double SumOfProductXLogY = 0;
			double SumOfLogY = 0;
			double SumOfLogYSquared = 0;
			double SumOfLogYByN = 0;

			int SampleCount = X.Length;

			for (var i = 0; i < SampleCount; i++)
			{
				SumOfX += X[i];
				SumOfXSquared += Math.Pow(X[i], 2);
				SumOfProductXLogY += X[i] * Math.Log(Y[i]);
				SumOfLogY += Math.Log(Y[i]);
				SumOfLogYSquared += Math.Pow(Math.Log(Y[i]), 2);
				SumOfLogYByN += Math.Log(Y[i]) / SampleCount;
			}

			this.b = (SumOfProductXLogY - SumOfX * SumOfLogY / SampleCount) / (SumOfXSquared - Math.Pow(SumOfX, 2) / SampleCount);
			this.a = Math.Exp(SumOfLogY / SampleCount - this.b * SumOfX / SampleCount);
			this.rSquared = Math.Pow(SumOfProductXLogY - SumOfX * SumOfLogY / SampleCount, 2) / ((SumOfXSquared - Math.Pow(SumOfX, 2) / SampleCount) * (SumOfLogYSquared - Math.Pow(SumOfLogY, 2) / SampleCount));

			double MAEDenominator = 0;
			double RMSEDenominatorSquared = 0;

			for (var i = 0; i < SampleCount; i++)
			{
				MAEDenominator += Math.Abs(Y[i] - this.a * Math.Exp(this.b * X[i]));
				RMSEDenominatorSquared += (Y[i] - this.a * Math.Exp(this.b * X[i])) * (Y[i] - this.a * Math.Exp(this.b * X[i]));
			}

			this.MeanAbsoluteError = MAEDenominator / SampleCount;
			this.RootMeanSquaredError = Math.Sqrt(RMSEDenominatorSquared / SampleCount);
		}

		public double CalculatePrediction(double x)
		{
			return this.a * Math.Exp(this.b * x);
		}
	}

//	public class Polynomial
//	{
//	}

	[Serializable]
	public class LengthMismatch : Exception
	{
		public LengthMismatch() : base() { }
		public LengthMismatch(string message) : base(message) { }
		public LengthMismatch(string message, Exception inner) : base(message, inner) { }
	}
}
'@

Add-Type -TypeDefinition $TypeDefinition

$TypeDefinition = @'
using System;
using System.IO;
using System.Text.RegularExpressions;

namespace SqlServerMaintenance
{
	public class Backup
	{
		public string DatabaseName;
		public string BackupType;
		public int Pages;
		public decimal seconds;
		public decimal MBPerSecond;
	}

	public class BackupFileInfo
	{
		public string FullName;
		public string Name;
		public string BaseName;
		public string Extension;
		public DateTimeOffset BackupDate;
		public string BackupType;
		public string BackupFamily;
		public int? SequenceNumber;

		private void ParseFileName ()
		{
			try
			{
				Match RegexMatch = Regex.Match(this.BaseName, @"(.+)_(\d{14})(?:\.(\d{2}))?$");

				if (RegexMatch.Success)
				{
					this.BackupFamily = RegexMatch.Groups[1].Value + "_" + RegexMatch.Groups[2].Value;

					string DateString = RegexMatch.Groups[2].Value;

					this.BackupDate = DateTimeOffset.ParseExact(DateString, "yyyyMMddHHmmss", null, System.Globalization.DateTimeStyles.AssumeUniversal);

					if (RegexMatch.Groups[3].Success)
					{
						this.SequenceNumber = int.Parse(RegexMatch.Groups[3].Value);
					}
				}
				else
				{
					throw new SqlServerMaintenance.InvalidBackupFileName(String.Format("Invalid backup file name: {0}", this.FullName));
				}
			}
			catch
			{
				throw new SqlServerMaintenance.InvalidBackupFileName(String.Format("Invalid backup file name: {0}", this.FullName));
			}
		}

		private void SetBackupType ()
		{
			switch (this.Extension.ToLower())
			{
				case ".bak":
					this.BackupType = "full";

					break;
				case ".dif":
					this.BackupType = "diff";

					break;
				case ".trn":
					this.BackupType = "log";

					break;
				default:
					throw new SqlServerMaintenance.InvalidBackupType("Unknown backup file type.");
			}
		}

		public BackupFileInfo(string FileName)
		{
			System.IO.FileInfo FileInfo = new System.IO.FileInfo(FileName);

			this.FullName = FileInfo.FullName;
			this.Name = FileInfo.Name;
			this.BaseName = FileInfo.Name.Remove(FileInfo.Name.Length - FileInfo.Extension.Length);
			this.Extension = FileInfo.Extension;

			this.ParseFileName();
			this.SetBackupType();
		}
	}

	public class CheckDb
	{
		public string DatabaseName;
		public int Error;
		public int Level;
		public int State;
		public string MessageText;
		public string RepairLevel;
		public int? Status;
		public int? DbId;
		public int? DbFragId;
		public int? ObjectId;
		public int? IndexId;
		public Int64? PartitionId;
		public Int64? AllocUnitId;
		public int? RidDbId;
		public int? RidPruId;
		public int? File;
		public int? Page;
		public int? Slot;
		public int? RefDbId;
		public int? RefPruId;
		public int? RefFile;
		public int? RefPage;
		public int? RefSlot;
		public int? Allocation;
	}

	public class CheckDbResult
	{
		public string DatabaseName;
		public bool IsNoIndex;
		public string CheckDBOptions;
		public string CheckDbStatus;
	}

	public class DatabasePrimaryFile
	{
		public string DatabaseName;
		public int DatabaseVersion;
		public int Collation;
		public DatabasePrimaryLogicalFile[] LogicalFile;
	}

	public class DatabasePrimaryLogicalFile
	{
		public int Status;
		public int FileID;
		public string LogicalFileName;
		public string FileName;
	}

	public class DatabaseMailItem
	{
		public string SqlInstance;
		public int MailItemID;
		public string Recipients;
		public string Subject;
	}

	public class DatabaseSnapshot
	{
		public string DatabaseSnapshotName;
		public Microsoft.SqlServer.Management.Smo.DatabaseStatus Status;
		public Microsoft.SqlServer.Management.Smo.RecoveryModel RecoveryModel;
		public Microsoft.SqlServer.Management.Smo.CompatibilityLevel CompatibilityLevel;
		public string Owner;
		public string DatabaseSnapshotBaseName;

		public Microsoft.SqlServer.Management.Smo.Database Database;

		public DatabaseSnapshot(Microsoft.SqlServer.Management.Smo.Database SmoDatabase)
		{
			this.DatabaseSnapshotName = SmoDatabase.Name;
			this.Status = SmoDatabase.Status;
			this.RecoveryModel = SmoDatabase.RecoveryModel;
			this.CompatibilityLevel = SmoDatabase.CompatibilityLevel;
			this.Owner = SmoDatabase.Owner;
			this.DatabaseSnapshotBaseName = SmoDatabase.DatabaseSnapshotBaseName;

			this.Database = SmoDatabase;
		}
	}

	public class DatabaseTransactionLogInfo
	{
		public string DatabaseName;
		public Int16 FileID;
		public Int64 VlfBeginOffset;
		public float VlfSizeMB;
		public Int64 VlfSequenceNumber;
		public string VlfCreateLsn;
		public float RunningSizeMB;
	}

	public class FullTextIndex
	{
		public string SqlInstanceName;
		public string DatabaseName;
		public string SchemaName;
		public string TableName;
		public string CatalogName;
		public IndexMode Mode;
	}

	public class Index
	{
		public string SqlInstanceName;
		public string DatabaseName;
		public string SchemaName;
		public string TableName;
		public string IndexName;
		public int? PartitionNumber;
		public IndexMode Mode;
	}

	public class OrphanedDatabasePhysicalFile
	{
		public string BaseName { get; private set; }
		public string Name;
		public string DirectoryName;
		public string FullName;
		public string Extension;
		public string FileType { get; private set; }

		public OrphanedDatabasePhysicalFile(string Path)
		{
			var File = new FileInfo(Path);

			this.BaseName = System.IO.Path.GetFileNameWithoutExtension(Path);
			this.Name = File.Name;
			this.DirectoryName = File.DirectoryName;
			this.FullName = File.FullName;
			this.Extension = File.Extension;

			switch (File.Extension.ToLower())
			{
				case ".ldf":
					this.FileType = "Log Data File";
					break;

				case ".mdf":
					this.FileType = "Master Data File";
					break;

				case ".ndf":
					this.FileType = "Secondary Data File";
					break;

				case ".tuf":
					this.FileType = "Transaction Undo File";
					break;

				case ".ss":
					this.FileType = "Database Snapshot";
					break;

				default:
					this.FileType = "Unknown";
					break;
			}
		}
	}

	public class OrphanedDatabaseUser
	{
		public string DatabaseName;
		public string DatabaseUser;
		public string LoginName;
		public string SidString { get; private set; }
		public Microsoft.SqlServer.Management.Smo.AuthenticationType? AuthenticationType;
		public Microsoft.SqlServer.Management.Smo.LoginType? LoginType;

		public OrphanedDatabaseUser(Microsoft.SqlServer.Management.Smo.User DatabaseUser)
		{
			this.DatabaseName = DatabaseUser.Parent.Name;
			this.DatabaseUser = DatabaseUser.Name;
			this.SidString = BitConverter.ToString(DatabaseUser.Sid).Replace("-", string.Empty);
		}
	}

	public class Restore
	{
		public string DatabaseName;
		public string BackupDatabaseName;
		public System.Guid DatabaseGUID;
		public System.IO.FileInfo[] BackupFileName;
		public DateTimeOffset BackupStartDate;
		public DateTimeOffset BackupFinishDate;
		public string BackupType;
		public Int16 BackupPosition;
		public string RecoveryModel;
		public decimal FirstLSN;
		public decimal LastLSN;
		public decimal CheckpointLSN;
		public decimal DatabaseBackupLSN;
		public string RestoreDML;
	}

	public class SqlDataFileUsage
	{
		public string SqlInstance;
		public string DatabaseName;
		public string FileGroupName;
		public string DataFileName;
		public int? DataFileSize;
		public int DataFileUsedSpace;
		public int? DataFileAvailableSpace;

		public decimal? DataFileAvailablePercent
		{
			get
			{
				if (DataFileSize != null && DataFileAvailableSpace != null)
				{
					decimal percentage = Math.Round(Convert.ToDecimal(DataFileAvailableSpace.GetValueOrDefault()) / DataFileSize.GetValueOrDefault() * 100, 2, MidpointRounding.AwayFromZero);

					return percentage;
				}
				else
				{
					return null;
				}
			}
		}

		public int RecommendedDataFileSize;
		public double? Reliability;
		public int? RecommendedAutoGrowth;
		public double? DailyGrowthRate;
	}

	public class SqlLogFileGrowth
	{
		public string DatabaseName;
		public string LogFileName;
		public int LogFileSize;
		public string GrowthType;
		public int AutoGrowth;

		public decimal? AutoGrowthPercentageOfFileSize
		{
			get
			{
				decimal? AutoGrowthMB = null;

				switch (GrowthType.ToLower())
				{
					case "kb":
						AutoGrowthMB = AutoGrowth / 1024;

						break;
					case "mb":
						AutoGrowthMB = AutoGrowth;

						break;
					case "gb":
						AutoGrowthMB = AutoGrowth * 1024;

						break;
				}

				if (AutoGrowthMB != null)
				{
					decimal percentage = Math.Round(AutoGrowthMB.GetValueOrDefault() / LogFileSize * 100, 2, MidpointRounding.AwayFromZero);

					return percentage;
				}
				else
				{
					return null;
				}
			}
		}

		public int MinimumRecommendedAutoGrowth;
	}

	public class SqlLogFileVLFCount
	{
		public string SqlInstance;
		public string DatabaseName;
		public int TotalVLFCount;
	}

	public class SqlLogShip
	{
		public System.DateTime? DateTime;
		public string DatabaseName;
		public string Transcript;
	}

	public class SqlLogShippingPrimary
	{
		public string PrimaryID;
		public string PrimaryDatabase;
		public System.IO.DirectoryInfo BackupDirectory;
		public System.IO.DirectoryInfo BackupShare;
		public int BackupRetentionPeriod_Minutes;
		public string MonitorServer;
		public string ServerSecurityMode;
		public string BackupCompression;
		public string PrimaryServer;
		public int BackupThreshold_Minutes;
		public string ThresholdAlertEnabled;
		public System.IO.FileInfo LastBackupFile;
		public System.DateTime LastBackupDate;
		public int HistoryRetentionPeriod_Minutes;
		public string SecondaryServer;
		public string SecondaryDatabase;
	}

	public class SqlLogShippingSecondary
	{
		public string SecondaryID;
		public string PrimaryServer;
		public string PrimaryDatabase;
		public System.IO.DirectoryInfo BackupSourceDirectory;
		public System.IO.DirectoryInfo BackupDestinationDirectory;
		public int FileRetentionPeriod_Minutes;
		public string MonitorServer;
		public string MonitorServerSecurityMode;
		public System.IO.FileInfo LastCopiedFile;
		public System.DateTime LastCopiedDate;
		public string SecondaryDatabase;
		public int RestoreDelay_Minutes;
		public string RestoreAll;
		public string RestoreMode;
		public string DisconnectUsers;
		public int BlockSize;
		public int BufferCount;
		public int MaxTransferSize;
		public System.IO.FileInfo LastRestoredFile;
		public System.DateTime LastRestoredDate;
	}

	public class SqlQueryStore
	{
		public string DatabaseName;
		public int? CurrentStorageSizeInMB;
		public int? MaxStorageSizeInMB;

		public decimal? StorageAvailablePercent
		{
			get
			{
				decimal? AvailablePercent = null;

				if (CurrentStorageSizeInMB != null && MaxStorageSizeInMB != null)
				{
					AvailablePercent = Math.Round(Convert.ToDecimal(100 - (Convert.ToDecimal(CurrentStorageSizeInMB) / MaxStorageSizeInMB * 100)), 2, MidpointRounding.AwayFromZero);
				}

				return AvailablePercent;
			}
		}

		public string DesiredState;
		public string ActualState;
		public int? ReadOnlyReason;

		public string ReadOnlyReasonDescription
		{
			get
			{
				switch (ReadOnlyReason)
				{
					case 1:
						return "The database is in read-only mode.";
					case 2:
						return "The database is in single-user mode.";
					case 4:
						return "The database is in emergency mode";
					case 8:
						return "The database is secondary replica.";
					case 65536:
						return "The Query Store has reached the size limit set by the MAX_STORAGE_SIZE_MB option.";
					case 131072:
						return "The number of different statements in Query Store has reached the internal memory limit. Consider removing queries that you do not need or upgrading to a higher service tier to enable transferring Query Store to read-write mode.";
					case 262144:
						return "Size of in-memory items waiting to be persisted on disk has reached the internal memory limit. Query Store will be in read-only mode temporarily until the in-memory items are persisted on disk.";
					case 524288:
						return "Database has reached disk size limit. Query Store is part of user database, so if there is no more available space for a database, that means that Query Store cannot grow further anymore.";
					default:
						if (ReadOnlyReason == null || ReadOnlyReason == 0 )
						{
							return null;
						}
						else
						{
							return "Unknown read-only status: " + ReadOnlyReason;
						}
				}
			}
		}
	}

	public class TableStatistics
	{
		public string DatabaseName;
		public string SchemaName;
		public string ObjectName;
		public string StatisticsName;
		public Int64? RowCount;
		public Int64? ModificationCount;
		public string Method;
		public int? RowCountThreshold;
		public int? ModificationCountThreshold;
		public string StatisticsOptions;
	}

	public class TransparentDataEncryptionStatus
	{
		public string DatabaseName;
		public string EncryptionState;
		public float? PercentComplete;
		public string KeyAlgorithm;
		public int? KeyLength;
		public string EncryptorType;
		public DateTimeOffset EncryptionKeyCreateDate;
		public DateTimeOffset EncryptionKeyModifyDate;
		public DateTimeOffset EncryptionKeyRegenerateDate;
		public DateTimeOffset EncryptionDate;
		public string EncryptionScanSate;
		public DateTimeOffset? EncryptionScanModifyDate;
	}

	[Serializable]
	public class InvalidBackupType : Exception
	{
		public InvalidBackupType() : base() { }
		public InvalidBackupType(string message) : base(message) { }
		public InvalidBackupType(string message, Exception inner) : base(message, inner) { }
	}

	[Serializable]
	public class InvalidBackupFileName : Exception
	{
		public InvalidBackupFileName() : base() { }
		public InvalidBackupFileName(string message) : base(message) { }
		public InvalidBackupFileName(string message, Exception inner) : base(message, inner) { }
	}

	public enum IndexMode
	{
		None,
		Reorganize,
		Rebuild,
	}
}
'@

$ReferencedAssemblies = @(
	[AppDomain]::CurrentDomain.GetAssemblies().where({$_.ManifestModule.Name -eq 'Microsoft.SqlServer.Smo.dll'}).Location
	[AppDomain]::CurrentDomain.GetAssemblies().where({$_.ManifestModule.Name -eq 'Microsoft.SqlServer.SqlEnum.dll'}).Location
	[AppDomain]::CurrentDomain.GetAssemblies().where({$_.ManifestModule.Name -eq 'Microsoft.SqlServer.Management.Sdk.Sfc.dll'}).Location
	[AppDomain]::CurrentDomain.GetAssemblies().where({$_.ManifestModule.Name -eq 'Microsoft.SqlServer.ConnectionInfo.dll'}).Location
	'System.Text.RegularExpressions'
)

$TypeParameters = @{
	TypeDefinition = $TypeDefinition
	ReferencedAssemblies = $ReferencedAssemblies
	WarningAction = 'Ignore'
	IgnoreWarnings = $true
}

Add-Type @TypeParameters

Remove-Variable -Name @('TypeDefinition', 'ReferencedAssemblies', 'TypeParameters')
#EndRegion


#Region Supporting Functions
function Export-SecureString {
	<#
	.SYNOPSIS
	Export a secure string as an encrypted base64 string.
	.DESCRIPTION
	Export a secure string as an encrypted base64 string.
	.PARAMETER Password
	The secure string to export.
	.PARAMETER Thumbprint
	The thumbprint of the X509 certificate to use for encryption. The certificate must be in the local machine's personal certificate store (Cert:\LocalMachine\My).
	.PARAMETER CertificatePath
	The file path of the X509 certificate to use for encryption in PEM format.
	.PARAMETER KeyPath
	The file path of the private key corresponding to the X509 certificate in PEM format.
	.EXAMPLE
	$Password = Read-Host -Prompt 'Enter password' -AsSecureString
	Export-SecureString -Password $Password -Thumbprint '1234567890abcdef1234567890abcdef12345678'

	Exports the secure string in $Password as an encrypted base64 string using the specified certificate's public key for encryption.
	.EXAMPLE
	$Password = Read-Host -Prompt 'Enter password' -AsSecureString
	Export-SecureString -Password $Password -CertificatePath 'C:\path\to\certificate.pem' -KeyPath 'C:\path\to\privatekey.key'

	Exports the secure string in $Password as an encrypted base64 string using the specified certificate's public key for encryption.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'low',
		DefaultParameterSetName = 'ByThumbprint'
	)]

	[OutputType([System.String])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[SecureString]$Password,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByThumbprint'
		)]
		[ValidateNotNullOrEmpty()]
		[System.String]$Thumbprint,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByPath'
		)]
		[string]$CertificatePath,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByPath'
		)]
		[string]$KeyPath
	)

	begin {
	}

	process {
		try {
			switch ($PSCmdlet.ParameterSetName) {
				'ByPath' {
					$X509Certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile($CertificatePath, $KeyPath)
				}
				'ByThumbprint' {
					$StoreName = [System.Security.Cryptography.X509Certificates.StoreName]::My
					$StoreLocation = [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine

					$X509Store = [System.Security.Cryptography.X509Certificates.X509Store]::New($StoreName, $StoreLocation)

					$X509Store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly)

					$X509Certificate2Collection = $X509Store.Certificates.Find([System.Security.Cryptography.X509Certificates.X509FindType]::FindByThumbprint, $Thumbprint, $true)

					if ($X509Certificate2Collection.Count -eq 0) {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Unable to find valid certificate.'),
							'1',
							[System.Management.Automation.ErrorCategory]::OpenError,
							$Thumbprint
						)
					}

					$X509Certificate = $X509Certificate2Collection[0]
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('An unexpected error has occurred.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidOperation,
						$PSCmdlet.ParameterSetName
					)
				}
			}

			$RSAPublicKey = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($X509Certificate)

			$ByteArray = [System.Text.Encoding]::UTF8.GetBytes([System.Runtime.InteropServices.Marshal]::PtrToStringAuto([System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($Password)))

			$EncryptedByteArray = $RSAPublicKey.Encrypt($ByteArray, [System.Security.Cryptography.RSAEncryptionPadding]::OaepSHA512)

			$Base64String = [Convert]::ToBase64String($EncryptedByteArray)

			$Base64String
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -eq 'ByThumbprint') {
				$X509Store.Close()
				$X509Store.Dispose()
			}
		}
	}

	end {
	}
}

function Get-DatabaseTransactionLogInfoDataSet {
	<#
	.SYNOPSIS
	Get database transaction log information.
	.DESCRIPTION
	Get database transaction log information.
	.PARAMETER ServerInstance
	Specifies the name of a SQL Server instance.
	.PARAMETER SqlConnection
	Specifies SQL Server connection.
	.PARAMETER DatabaseName
	Specifies the name of the database to gather log file information.
	.EXAMPLE
	Get-DatabaseTransactionLogInfoDataSet -ServerInstance . -DatabaseName MyDatabase

	Returns transaction log information for MyDatabase on local SQL Server instance.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType(
		[System.Data.DataTable],
		[System.Array]
	)]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName
	)

	begin {
		$Query_VLFs = 'SELECT file_id AS FileId
			,	vlf_begin_offset AS VlfBeginOffset
			,	vlf_size_mb AS VlfSizeMB
			,	vlf_sequence_number AS VlfSequenceNumber
			,	vlf_create_lsn AS VlfCreateLSN
			,	SUM(vlf_size_mb) OVER (PARTITION BY file_id ORDER BY vlf_begin_offset) AS RunningSizeMB
			FROM sys.dm_db_log_info(DEFAULT)
			ORDER BY vlf_begin_offset;'
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlCommandText' = $Query_VLFs
				'OutputAs' = 'DataSet'
			}

			if ($PSCmdlet.ParameterSetName -eq 'ServerInstance') {
				$SqlClientDataSetParameters.Add('ServerInstance', $ServerInstance)
				$SqlClientDataSetParameters.Add('DatabaseName', $DatabaseName)
			} else {
				$SqlConnection.ChangeDatabase($DatabaseName)

				$SqlClientDataSetParameters.Add('SqlConnection', $SqlConnection)
			}

			$VLFDataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			,$VLFDataTable.Tables[0]
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-MaintenanceDatabaseVersion {
	<#
	.SYNOPSIS
	Returns the maintenance database version.
	.DESCRIPTION
	Returns the maintenance database version.
	.PARAMETER SmoServerObject
	SQL Server Management Object.
	.EXAMPLE
	Get-MaintenanceDatabaseVersion -SmoServerObject $SmoServerObject

	Returns the database version of the maintenance database.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([version])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		$InformationSchema_FormatString = "SELECT TABLE_NAME
			FROM INFORMATION_SCHEMA.TABLES
			WHERE TABLE_TYPE = N'BASE TABLE'
				AND TABLE_SCHEMA = N'{0}'
				AND TABLE_NAME = N'{1}';"
		$DatabaseVersion_FormatString = 'SELECT Version FROM [{0}].[{1}];'

		$StringArray = @(
			$Script:PSMConfig.Config.AdminDatabase.SchemaName,
			$Script:PSMConfig.Config.AdminDatabase.DatabaseVersion.TableName
		)
	}

	process {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName

			$DatabaseObject = $SmoServerObject.Databases[$AdminDatabaseName]

			if ($DatabaseObject -is [Microsoft.SqlServer.Management.Smo.Database]) {
				$SqlClientDataSetParameters = @{
					'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
					'DatabaseName' = $AdminDatabaseName
					'SqlCommandText' = [string]::Format($InformationSchema_FormatString, $StringArray)
					'OutputAs' = 'DataRow'
				}

				$SqlClientDataSet = Get-SqlClientDataSet @SqlClientDataSetParameters

				if (@($SqlClientDataSet).Count -eq 0) {
					[version]'1.0.0'
				} else {
					$SqlClientDataSetParameters = @{
						'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
						'DatabaseName' = $AdminDatabaseName
						'SqlCommandText' = [string]::Format($DatabaseVersion_FormatString, $StringArray)
						'OutputAs' = 'DataRow'
					}

					$SqlClientDataSet = Get-SqlClientDataSet @SqlClientDataSetParameters

					[version]$SqlClientDataSet.Version
				}
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-SqlBackupFile {
	<#
	.SYNOPSIS
	Gets list of backup files within directory.
	.DESCRIPTION
	Gets list of backup files within directory.
	.PARAMETER Path
	Specifies the backup path.
	.PARAMETER BackupType
	Specifies the type of backup operation to perform.
	.PARAMETER Exclude
	Full or differential Backup files to exclude.
	.EXAMPLE
	Get-SqlBackupFile -Path C:\SqlBackups

	Returns backup files of types full, diff, and transaction log from C:\SqlBackups.
	.EXAMPLE
	Get-SqlBackupFile -Path C:\SqlBackups -BackupType Full

	Returns backup files of types full from C:\SqlBackups.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([System.Collections.Generic.List[SqlServerMaintenance.BackupFileInfo]])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$Path,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[BackupType[]]$BackupType = @('full', 'diff', 'log'),

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.IO.FileInfo[]]$Exclude
	)

	begin {
		try {
			if ($PSBoundParameters.ContainsKey('Exclude')) {
				if ($BackupType -contains 'log') {
					if ($Exclude.Extension -contains '.trn') {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Log backups cannot have excluded files.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidOperation,
							$Exclude
						)
					}
				}
			}

			$IncludeFilesList = [System.Collections.Generic.List[string]]::New()

			switch ($BackupType) {
				'full' {
					$IncludeFilesList.Add('*.bak')
				}
				'diff' {
					$IncludeFilesList.Add('*.dif')
				}
				'log' {
					$IncludeFilesList.Add('*.trn')
				}
			}
		}
		catch {
			throw $_
		}
	}

	process {
		try {
			$Files = [System.Collections.Generic.List[SqlServerMaintenance.BackupFileInfo]]::New()

			foreach ($Extension in $IncludeFilesList) {
				$Files.AddRange([SqlServerMaintenance.BackupFileInfo[]][System.IO.Directory]::GetFiles($Path, $Extension))
			}

			if ($PSBoundParameters.ContainsKey('Exclude')) {
				[void]$Files.RemoveAll({$args.FullName -in $Exclude})
				[void]$Files.RemoveAll({$args.Name -in $Exclude.Name})
			}

			$Files
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-SqlServerTimeZone {
	<#
	.SYNOPSIS
	Retrieves time zone for SQL Server instance.
	.DESCRIPTION
	Retrieves time zone for SQL Server instance.
	.PARAMETER ServerInstance
	SQL Server host name and instance name.
	.PARAMETER SmoServer
	SQL Server Management Object.
	.EXAMPLE
	Get-SqlServerTimeZone -ServerInstance MySqlServer
	.EXAMPLE
	Get-SqlServerTimeZone -SmoServerObject $SmoServerObject
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'None',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.TimeZoneInfo])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1, 128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$SqlQuery = "DECLARE @TZName nvarchar(128);
			EXEC master.dbo.xp_regread 'HKEY_LOCAL_MACHINE', 'SYSTEM\CurrentControlSet\Control\TimeZoneInformation', 'TimeZoneKeyName', @TZName OUT;
			SELECT TimeZoneName = @TZName;"
	}

	process {
		try {
			$Results = Get-SqlClientDataSet -SqlConnection $SmoServerObject.ConnectionContext.SqlConnectionObject -SqlCommandText $SqlQuery -OutputAs 'DataRow'

			$TimeZoneName = $Results.TimeZoneName

			[System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneName)
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlToolsPath {
	<#
	.SYNOPSIS
	Return path to SQL Tools.
	.DESCRIPTION
	Return path to SQL Tools.
	.PARAMETER Session
	Specifies PS Session.
	.EXAMPLE
	Get-SqlToolsPath -Session $Session

	Return path to SQL Tools.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([System.String])]

	param (
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Management.Automation.RunSpaces.PSSession]$Session
	)

	begin {
		$HKLMPath = 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server\*\Tools\ClientSetup'
	}

	process {
		try {
			$CommandParameters = @{
				'ScriptBlock' = {
						param($Path)
						Get-ItemProperty -Path $Path -Name Path -ErrorAction SilentlyContinue | Sort-Object -Property Path | Select-Object -Last 1
					}
				'ArgumentList' = $HKLMPath
			}

			if ($PSBoundParameters.ContainsKey('Session')) {
				$CommandParameters.Add('Session', $Session)
			}

			$CommandOutput = Invoke-Command @CommandParameters

			if ($null -eq $CommandOutput) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Bin path not found.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$HKLMPath
				)
			} else {
				[System.IO.DirectoryInfo]$BinPath = $CommandOutput.Path
			}

			$BinPath.ToString()
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-TimeInTimeZone {
	<#
	.SYNOPSIS
	Returns DateTimeOffset from UTC date time.
	.DESCRIPTION
	Returns DateTimeOffset from UTC date time.
	.PARAMETER UTCDateTime
	Universal Coordinated Time (UTC).
	.PARAMETER TimeZone
	TimeZoneInfo Object.
	.PARAMETER TimeZoneId
	Time zone id string.
	.EXAMPLE
	Get-TimeInTimeZone -UTCDateTime '8/26/2021 9:43:23 PM' -TimeZone $TimeZone
	.EXAMPLE
	Get-TimeInTimeZone -UTCDateTime '8/26/2021 9:43:23 PM' -TimeZoneId 'Eastern Standard Time'
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'None',
		DefaultParameterSetName = 'TimeZoneId'
	)]

	[OutputType([System.DateTimeOffset])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.DateTime]$UTCDateTime,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TimeZone'
		)]
		[System.TimeZoneInfo]$TimeZone,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TimeZoneId'
		)]
		[ArgumentCompleter([ModuleArgumentCompleter])]
		[string]$TimeZoneId
	)

	 begin {
	 }

	 process {
		try {
			if ($PSCmdlet.ParameterSetName -eq 'TimeZoneId') {
				[System.TimeZoneInfo]$TimeZone = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
			}

			$LocalTime = [System.TimeZoneInfo]::ConvertTimeFromUtc($UTCDateTime, $TimeZone)

			$DateTimeOffset = [DateTimeOffset]::New($LocalTime, $TimeZone.GetUtcOffset($LocalTime))

			if ($TimeZone.IsAmbiguousTime($DateTimeOffset)) {
				Write-Warning 'Ambiguous time'
			}

			$DateTimeOffset
		}
		catch {
			throw $_
		}
	}

	 end {
	 }
}

function Import-SecureString {
	<#
	.SYNOPSIS
	Import a secure string from an encrypted base64 string.
	.DESCRIPTION
	Import a secure string from an encrypted base64 string.
	.PARAMETER EncryptedBase64String
	The encrypted base64 string to import.
	.PARAMETER Thumbprint
	The thumbprint of the X509 certificate to use for decryption. The certificate must be in the local machine's personal certificate store (Cert:\LocalMachine\My).
	.PARAMETER CertificatePath
	The file path of the X509 certificate to use for decryption in PEM format.
	.PARAMETER KeyPath
	The file path of the private key corresponding to the X509 certificate in PEM format.
	.EXAMPLE
	$EncryptedBase64String = 'Base64StringHere'
	Import-SecureString -EncryptedBase64String $EncryptedBase64String -Thumbprint '1234567890abcdef1234567890abcdef12345678'

	Imports the encrypted base64 string in $EncryptedBase64String as a secure string using the specified certificate's private key for decryption.
	.EXAMPLE
	$EncryptedBase64String = 'Base64StringHere'
	Import-SecureString -EncryptedBase64String $EncryptedBase64String -CertificatePath 'C:\path\to\certificate.pem' -KeyPath 'C:\path\to\privatekey.key'

	Imports the encrypted base64 string in $EncryptedBase64String as a secure string using the specified certificate's private key for decryption.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'low',
		DefaultParameterSetName = 'ByThumbprint'
	)]

	[OutputType([SecureString])]

	param(
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateNotNullOrEmpty()]
		[System.String]$EncryptedBase64String,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByThumbprint'
		)]
		[ValidateNotNullOrEmpty()]
		[System.String]$Thumbprint,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByPath'
		)]
		[string]$CertificatePath,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByPath'
		)]
		[string]$KeyPath
	)

	begin {
	}

	process {
		try {
			switch ($PSCmdlet.ParameterSetName) {
				'ByPath' {
					$X509Certificate = [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPemFile($CertificatePath, $KeyPath)
				}
				'ByThumbprint' {
					$StoreName = [System.Security.Cryptography.X509Certificates.StoreName]::My
					$StoreLocation = [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine

					$X509Store = [System.Security.Cryptography.X509Certificates.X509Store]::New($StoreName, $StoreLocation)

					$X509Store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly)

					$X509Certificate2Collection = $X509Store.Certificates.Find([System.Security.Cryptography.X509Certificates.X509FindType]::FindByThumbprint, $Thumbprint, $true)

					if ($X509Certificate2Collection.Count -eq 0) {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Unable to find valid certificate.'),
							'1',
							[System.Management.Automation.ErrorCategory]::OpenError,
							$Thumbprint
						)
					}

					$X509Certificate = $X509Certificate2Collection[0]
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('An unexpected error has occurred.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidOperation,
						$PSCmdlet.ParameterSetName
					)
				}
			}

			try {
				$RSAPrivateKey = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($X509Certificate)
			}
			catch {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Cannot open private key.  Ensure the certificate has an associated private key and that the current user context has permission to access the private key.'),
					'1',
					[System.Management.Automation.ErrorCategory]::OpenError,
					$Thumbprint
				)
			}

			$EncryptedByteArray = [Convert]::FromBase64String($EncryptedBase64String)

			$SecureString = [SecureString]::New()

			foreach ($Character in [System.Text.Encoding]::UTF8.GetString($RSAPrivateKey.Decrypt($EncryptedByteArray, [System.Security.Cryptography.RSAEncryptionPadding]::OaepSHA512)).ToCharArray()) {
				$SecureString.AppendChar($Character)
			}

			$SecureString
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -eq 'ByThumbprint') {
				$X509Store.Close()
				$X509Store.Dispose()
			}
		}
	}

	end {
	}
}

function Initialize-ModuleConfiguration {
	<#
	.SYNOPSIS
	Initializes the module configuration.
	.DESCRIPTION
	Initializes the module configuration. If the configuration file does not exist, a new configuration file will be created with default values.
	.PARAMETER Mode
	Specifies the mode in which the module will be used. Valid values are 'Interactive' and 'NonInteractive'. If not specified, the mode will be determined based on the user interactivity of the current environment.
	.EXAMPLE
	Initialize-ModuleConfiguration -Mode Interactive
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateSet('Interactive', 'NonInteractive')]
		[string]$Mode
	)

	begin {
		try {
			if (-not $PSBoundParameters.ContainsKey('Mode')) {
				if ([Environment]::UserInteractive) {
					$Mode = 'Interactive'
				} else {
					$Mode = 'NonInteractive'
				}
			}

			$Script:Mode = $Mode
		}
		catch {
			throw $_
		}
	}

	process {
		try {
			#Region Base Configuration
			if ($PSVersionTable.PSEdition -eq 'Core') {
				if ($PSVersionTable.Platform -eq 'Win32NT') {
					$AllUsersProfile = $Env:ALLUSERSPROFILE
					$DomainName = $Env:USERDNSDOMAIN
				} else {
					$AllUsersProfile = '/etc'
					$DomainName = [Environment]::UserDomainName
				}
			} else {
				$AllUsersProfile = $Env:ALLUSERSPROFILE
				$DomainName = $Env:USERDNSDOMAIN
			}

			$ModuleName = ($PSCommandPath -as [System.IO.FileInfo]).BaseName

			$ConfigurationPath = Join-Path -Path $(Join-Path -Path $AllUsersProfile -ChildPath 'PowerShell') -ChildPath $ModuleName
			$EmailPath = Join-Path -Path $ConfigurationPath -ChildPath 'Email'

			$Script:ConfigurationFile = Join-Path -Path $ConfigurationPath -ChildPath "$ModuleName.config"

			if (-not (Test-Path -LiteralPath $ConfigurationPath)) {
				[void][System.IO.Directory]::CreateDirectory($ConfigurationPath)
			}

			if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
				if (Test-Path -Path 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server') {
					$RegistryKey = Get-Item -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Microsoft SQL Server'

					if ($null -ne $RegistryKey.GetValue('InstalledInstances', $null)) {
						$Ace = New-ACE -User @('NT SERVICE\MSSQLSERVER', 'NT SERVICE\SQLSERVERAGENT') -FileSystemRight FullControl

						if (-not (Test-FolderAcl -Path $ConfigurationPath -FileSystemAccessRule $Ace)) {
							try {
								Set-FolderAcl -Path $ConfigurationPath -FileSystemAccessRule $Ace
							}
							catch {
								Write-Warning 'Failed to set folder ACL for the configuration folder. Import the module with elevated permissions to set the ACL.  The folder permissions are necessary to allow for SQL Server Agent to write to the configuration file when running in NonInteractive mode.'
							}
						}
					}
				}
			}

			if (-not (Test-Path -LiteralPath $EmailPath)) {
				[void][System.IO.Directory]::CreateDirectory($EmailPath)
			}

			$PSManifestFile = $PSCommandPath -replace '.psm1$', '.psd1'

			$PrivateData = (Import-PowerShellDataFile -LiteralPath $PSManifestFile).PrivateData
			[xml]$DefaultConfiguration = $PrivateData.DefaultConfiguration

			if (-not (Test-Path -Path $Script:ConfigurationFile)) {
				$DefaultConfiguration.Config.SMTPSettings.PickupDirectory.Path = [string]$EmailPath
				$DefaultConfiguration.Config.EmailNotification.SenderAddress = [string]::Format('{0}_MSSQLSERVER<{0}_MSSQLSERVER@{1}>', [Environment]::MachineName, $DomainName)

				$DefaultConfiguration.Save($Script:ConfigurationFile)
			}

			[xml]$Script:PSMConfig = Get-Content $Script:ConfigurationFile -Raw
			#EndRegion

			#Region Update Configuration Version
			if ($null -eq $Script:PSMConfig.SelectSingleNode('//Config/Version')) {
				$NewElement = $Script:PSMConfig.CreateElement('Version')
				$NewElement.InnerText = '1.0.0'

				[void]$Script:PSMConfig.Config.InsertBefore($NewElement, $Script:PSMConfig.Config.SmtpSettings)
			}

			if ([version]$Script:PSMConfig.Config.Version -lt [version]$DefaultConfiguration.Config.Version) {
				Update-PSMConfiguration -DefaultConfiguration $DefaultConfiguration
			} elseif ([version]$Script:PSMConfig.Config.Version -gt [version]$DefaultConfiguration.Config.Version) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Configuration file version is newer than module version. Please update the module.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidData,
					$Script:ConfigurationFile
				)
			}
			#EndRegion

			if ($Mode -eq 'Interactive') {
				$Script:OutputMethod = 'ConsoleHost'
			} else {
				#Region Email Configuration
				$Script:OutputMethod = 'Email'

				$Script:TemplatePath = Join-Path -Path $PSScriptRoot -ChildPath $Script:PSMConfig.Config.EMailTemplates.TemplatePath -Resolve

				$Script:BaseMailMessageParameters = @{
					'MailFrom' = $Script:PSMConfig.Config.EmailNotification.SenderAddress
					'MailTo' = [string]::Join(',', $($Script:PSMConfig.Config.EmailNotification.Recipients.Recipient))
					'BodyAsHtml' = $true
				}

				switch ($Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod) {
					'Network' {
						$Script:BaseMailMessageParameters.Add('SmtpDeliveryMethod', 'Network')
						$Script:BaseMailMessageParameters.Add('SmtpServer', $Script:PSMConfig.Config.SMTPSettings.Network.SmtpServer)
						$Script:BaseMailMessageParameters.Add('SmtpPort', $Script:PSMConfig.Config.SMTPSettings.Network.SmtpPort)
						$Script:BaseMailMessageParameters.Add('UseTls', [System.Convert]::ToBoolean($Script:PSMConfig.Config.SMTPSettings.Network.UseTls))

						switch ($Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method) {
							'Anonymous' {
								# Do nothing.
							}
							'Basic' {
								if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
									$SecureStringParameters = @{
										'EncryptedBase64String' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.EncryptedBase64String
										'Thumbprint' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.Thumbprint
									}
								} else {
									$SecureStringParameters = @{
										'EncryptedBase64String' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.EncryptedBase64String
										'CertificatePath' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.CertificatePath
										'KeyPath' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.KeyPath
									}
								}

								$SecureString = Import-SecureString @SecureStringParameters
								$Credential = [System.Management.Automation.PSCredential]::New($Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpUsername, $SecureString)

								$Script:BaseMailMessageParameters.Add('Credential', $Credential)
							}
							Default {
								throw [System.Management.Automation.ErrorRecord]::New(
									[Exception]::New('Unknown SMTP authentication method.'),
									'1',
									[System.Management.Automation.ErrorCategory]::InvalidType,
									$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method
								)
							}
						}
					}
					'SpecifiedPickupDirectory' {
						if (Test-Path -Path $Script:PSMConfig.Config.SMTPSettings.PickupDirectory.Path -PathType Container) {
							$Script:BaseMailMessageParameters.Add('SmtpDeliveryMethod', 'SpecifiedPickupDirectory')
							$Script:BaseMailMessageParameters.Add('PickupDirectoryPath', $Script:PSMConfig.Config.SMTPSettings.PickupDirectory.Path)
						} else {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Pickup directory not found.'),
								'1',
								[System.Management.Automation.ErrorCategory]::ObjectNotFound,
								$Script:PSMConfig.Config.SMTPSettings.PickupDirectory.Path
							)
						}
					}
					Default {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Unknown SMTP delivery method.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidType,
							$Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod
						)
					}
				}
				#EndRegion

				#Region Assemblies
				if ($PSVersionTable.PSEdition -eq 'Core') {
					if ($PSVersionTable.PSVersion -lt [version]'7.6.0') {
						Write-Warning 'Some features may not function correctly in this version of PowerShell.'
					}

					if ($PSVersionTable.Platform -eq 'Win32NT') {
						$BinPath = Join-Path -Path $PSScriptRoot -ChildPath 'bin\ScottPlot\5.1.59\net10\win-x64' -Resolve
					} else {
						$BinPath = Join-Path -Path $PSScriptRoot -ChildPath 'bin\ScottPlot\5.1.59\net10\linux-x64' -Resolve
					}
				} else {
					$BinPath = Join-Path -Path $PSScriptRoot -ChildPath 'bin\ScottPlot\5.1.59\net462' -Resolve
				}

				$Assemblies = @(
					'ScottPlot.dll'
				)

				foreach ($Assembly in $Assemblies) {
					$AssemblyPath = Join-Path -Path $BinPath -ChildPath $Assembly -Resolve

					if (Test-Path -LiteralPath $AssemblyPath) {
						[void][System.Reflection.Assembly]::LoadFrom($AssemblyPath)
					} else {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New("Required assembly '$Assembly' not found."),
							'1',
							[System.Management.Automation.ErrorCategory]::ResourceUnavailable,
							$AssemblyPath
						)
					}
				}
				#EndRegion
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Invoke-ReplaceInvalidCharacter {
	<#
	.SYNOPSIS
	Replace special characters.
	.DESCRIPTION
	Replace special characters with another character.
	.PARAMETER InputString
	String to replace special characters.
	.EXAMPLE
	Invoke-ReplaceInvalidCharacter -InputString 'Some String'
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'None'
	)]

	[OutputType([System.String])]

	param(
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateNotNullOrEmpty()]
		[string]$InputString
	)

	begin {
		$InvalidCharacters = [string]::Join('', [System.IO.Path]::GetInvalidFileNameChars())

		$RegExString = [string]::Format('[{0}]|^\.$', [Regex]::Escape($InvalidCharacters))
	}

	process {
		$OutputString = $InputString

		$OutputString = $OutputString -replace $RegExString, '_'
		$OutputString = $OutputString -replace '^\.\.', '__'

		$OutputString
	}

	end {
	}
}

function Invoke-RetryScriptBlock {
	<#
	.SYNOPSIS
	Execute a script block.
	.DESCRIPTION
	Attempt to execute a script block up to the maximum retry attempts.
	.PARAMETER ScriptBlock
	Specifies the commands to run.
	.PARAMETER Arguments
	Supplies the values of local variables in the command.  Enter the values in a comma-separated list.
	.PARAMETER MaxRetry
	Specifies the maximum number of attempts to perform.
	.EXAMPLE
	Invoke-RetryScriptBlock -ScriptBlock @{Write-Host 'Hello World'}
	.EXAMPLE
	Invoke-RetryScriptBlock -ScriptBlock @{param($MyVar) Write-Host "Hello $MyVar"} -Arguments 'World'
	.NOTES
	Exponential Back-off Max == (2^n)-1
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	#[OutputType([PSObject])]

	Param(
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[scriptblock]$ScriptBlock,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[array]$Arguments,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 10)]
		[int]$MaxRetry = 3
	)

	begin {
		$Attempt = 1
	}

	process {
		do {
			try
			{
				$ScriptBlock.Invoke($Arguments)

				break
			}
			catch {
				$RetryDelay = ([math]::Pow(2, $Attempt) - 1) * 100

				Write-Verbose ([string]::Format('Error: {0}', $_.Exception.Message))
				Write-Verbose ([string]::Format('Attempt {0} of {1} failed.  Waiting {2} milliseconds before next attempt.', $Attempt, $MaxRetry, $RetryDelay))

				if ($Attempt -lt $MaxRetry) {
					Start-Sleep -Milliseconds $RetryDelay
				}
				else {
					throw $_
				}
			}

			$Attempt++
		} while ($Attempt -le $MaxRetry)
	}

	end {
	}
}

function Join-Path2 {
	<#
	.SYNOPSIS
	Combines a path and a child path into a single path.
	.DESCRIPTION
	Combines a path and a child path into a single path.
	.PARAMETER Path
	Specifies the main path to which the child-path is appended.
	.PARAMETER ChildPath
	Specifies the elements to append to the value of the 'Path' parameter.
	.PARAMETER AdditionalChildPath
	Specifies additional elements to append to the value of the Path parameter.
	.PARAMETER Resolve
	Indicates that this function should attempt to resolve the joined path.
	.EXAMPLE
	Join-Path2 -Path 'C:\path\' -ChildPath '\ChildPath'
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $true,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([string])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$Path,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$ChildPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string[]]$AdditionalChildPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$Resolve
	)

	begin {
	}

	process {
		try {
			$PathList = [Collections.Generic.List[string]]$Path

			$PathList.Add($ChildPath)

			if ($PSBoundParameters.ContainsKey('AdditionalChildPath')) {
				foreach ($item in $AdditionalChildPath) {
					$PathList.Add($item)
				}
			}

			[string]$OutputPath = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($PathList))

			if ($Resolve) {
				if (-not (Test-path -LiteralPath $OutputPath)) {
					throw [System.Management.Automation.ErrorRecord]::new(
						[System.IO.FileNotFoundException]::New('File not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$OutputPath
					)
				}
			}

			$OutputPath
		}
		catch {
			throw $_
		}
	}

	end{
	}
}

function New-ACE {
	<#
	.SYNOPSIS
	Add new ACE to file or folder.
	.DESCRIPTION
	Add Access Control Entry to file or folder.
	.PARAMETER User
	User(s) to apply ACE.
	.PARAMETER FileSystemRight
	File system rights.
	.PARAMETER InheritanceFlag
	Inheritance flags to set.
	.PARAMETER PropagationFlag
	Propagation flags to set.
	.PARAMETER AccessControlType
	Access control type.
	.EXAMPLE
	New-ACE -User domain\JSmith -FileSystemRight FullControl -InheritanceFlag ContainerInherit -PropagationFlag None -AccessControlType Allow
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low'
	)]

	[OutputType([System.Security.AccessControl.FileSystemAccessRule])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateNotNullOrEmpty()]
		[string[]]$User,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.FileSystemRights[]]$FileSystemRight,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.InheritanceFlags[]]$InheritanceFlag = @([System.Security.AccessControl.InheritanceFlags]::ContainerInherit, [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.PropagationFlags[]]$PropagationFlag = [System.Security.AccessControl.PropagationFlags]::None,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.AccessControlType]$AccessControlType = [System.Security.AccessControl.AccessControlType]::Allow
	)

	begin {
	}

	process {
		foreach ($UserItem in $User) {
			try {
				$NTAccount = [System.Security.Principal.NTAccount]::New($UserItem)

				if ($PSCmdlet.ShouldProcess($UserItem, 'Set ACE.')) {
					[System.Security.AccessControl.FileSystemAccessRule]::New($NTAccount, $FileSystemRight, $InheritanceFlag, $PropagationFlag, $AccessControlType)
				}
			}
			catch {
				throw $_
			}
		}
	}

	end {
	}
}

function Remove-BackupTestDatabase {
	<#
	.SYNOPSIS
	Remove backup test database.
	.DESCRIPTION
	Remove backup test database.
	.PARAMETER TestBackupSqlInstance
	Specifies the name of a SQL Server instance to perform backup tests.
	.PARAMETER DatabaseName
	Specifies the name of the database(s) to remove.
	.PARAMETER SmoServerObject
	SQL Server Management Object.
	.EXAMPLE
	Remove-BackupTestDatabase -TestBackupSqlInstance MySQLInstance
	.EXAMPLE
	Remove-BackupTestDatabase -TestBackupSqlInstance MySQLInstance -DatabaseName TestRecovery_6d7a29ab-5bf5-4d14-97bd-30ffaaa77854
	.EXAMPLE
	Remove-BackupTestDatabase -SmoServerObject $SmoServerObject
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$TestBackupSqlInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServer'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName
	)

	begin {
		try {
			$RegExString = '^TestRecovery_+([0-9A-Fa-f]{8}[-]?[0-9A-Fa-f]{4}[-]?[0-9A-Fa-f]{4}[-]?[0-9A-Fa-f]{4}[-]?[0-9A-Fa-f]{12})$'
			$ServerInstanceParameterSets = @('ServerInstance')
			$SmoServerParameterSets = @('SmoServer')

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($DatabaseName -notmatch $RegExString) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Database is not a test recovery database.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidArgument,
						$DatabaseName
					)
				}
			}

			if ($PSCmdlet.ParameterSetName -in $SmoServerParameterSets) {
				$CurrentDatabase = $SmoServerObject.ConnectionContext.CurrentDatabase
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerObject = Connect-SmoServer -ServerInstance $TestBackupSqlInstance
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
				'SqlCommandText' = 'SELECT sqlserver_start_time AS StartTime FROM sys.dm_os_sys_info;'
				'OutputAs' = 'DataRow'
			}

			$Results = Get-SqlClientDataSet @SqlClientDataSetParameters

			[datetime]$StartTime = $Results.StartTime

			$Databases = $SmoServerObject.Databases.where({$_.Name -match $RegExString -and $_.Status -eq 'Restoring'})

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases -contains $DatabaseName) {
					$Databases = $Databases.where({$_.Name -eq $DatabaseName})
				} else {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Database not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$DatabaseName
					)
				}
			}

			foreach ($Database in $Databases) {
				try {
					Write-Verbose "Checking Database $($Database.Name)"

					if ($Database.CreateDate -lt $StartTime -or $Database.CreateDate -lt $([DateTime]::Now).AddHours(-12)) {
						if ($PSCmdlet.ShouldProcess($Database.Name, 'Drop Database')) {
							$Database.Drop()
						}
					} else {
						Write-Verbose "Database $($Database.Name) will not removed."
					}
				}
				catch {
					throw $_
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $SmoServerParameterSets) {
				$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($CurrentDatabase)
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Set-FolderAcl {
	<#
	.SYNOPSIS
	Sets folder access control list (ACL).
	.DESCRIPTION
	Sets folder access control list (ACL).
	.PARAMETER Path
	Physical folder path.
	.PARAMETER FileSystemAccessRule
	File system access rule(s) to apply to the folder.
	.EXAMPLE
	Set-FolderAcl -Path 'C:\MyFolder' -FileSystemAccessRule (New-ACE -User 'domain\JSmith' -FileSystemRight FullControl)
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$Path,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.FileSystemAccessRule[]]$FileSystemAccessRule
	)

	begin {
	}

	process {
		try {
			$Acl = Get-Acl -Path $Path

			foreach ($FileSystemAccessRuleItem in $FileSystemAccessRule) {
				$Acl.AddAccessRule($FileSystemAccessRuleItem)
			}

			if ($PSCmdlet.ShouldProcess($Path, 'Set ACL')) {
				Set-ACL -Path $Path -AclObject $Acl
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Test-FolderAcl {
	<#
	.SYNOPSIS
	Add new ACE to file or folder.
	.DESCRIPTION
	Add Access Control Entry to file or folder.
	.PARAMETER Path
	Physical folder path.
	.PARAMETER FileSystemAccessRule
	File system access rule(s) to check against the folder ACL.
	.EXAMPLE
	Test-FolderAcl -Path 'C:\MyFolder' -FileSystemAccessRule (New-ACE -User 'domain\JSmith' -FileSystemRight FullControl)
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([bool])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$Path,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Security.AccessControl.FileSystemAccessRule[]]$FileSystemAccessRule
	)

	begin {
	}

	process {
		$Output = $true

		$Acl = Get-Acl -Path $Path

		foreach ($AccessRuleItem in $FileSystemAccessRule) {
			try {
				if ($Acl.Access.where({$_.IdentityReference.Value -eq $AccessRuleItem.IdentityReference.Value -and $_.FileSystemRights -eq $AccessRuleItem.FileSystemRights -and $_.AccessControlType -eq $AccessRuleItem.AccessControlType -and $_.InheritanceFlags -eq $AccessRuleItem.InheritanceFlags -and $_.PropagationFlags -eq $AccessRuleItem.PropagationFlags}).Count -eq 0) {
					$Output = $false
				}
			}
			catch {
				throw $_
			}
		}

		$Output
	}

	end {
	}
}

function Test-MaintenanceDatabase {
	<#
	.SYNOPSIS
	Tests maintenance database.
	.DESCRIPTION
	Tests maintenance database for expected objects and version.
	.PARAMETER SmoServerObject
	SQL Server Management Object.
	.EXAMPLE
	Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([PSCustomObject])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		$Output = [PSCustomObject]@{
			AdminDatabase = $false
			Version = $null
			UpgradeRequired = $false
			Statistics = [PSCustomObject]@{}
			Tests = [PSCustomObject]@{}
		}
	}

	process {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$AdminSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName

			$DatabaseObject = $SmoServerObject.Databases[$AdminDatabaseName]

			if ($DatabaseObject -is [Microsoft.SqlServer.Management.Smo.Database]) {
				$Output.AdminDatabase = $true

				$Output.Version = Get-MaintenanceDatabaseVersion -SmoServerObject $SmoServerObject

				if ($Output.Version -lt $Script:PSMConfig.Config.Version) {
					$Output.UpgradeRequired = $true
				} elseif ($Output.Version -gt $Script:PSMConfig.Config.Version) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Maintenance database version is newer than module version.  Please update the module.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidData,
						$Output.Version
					)
				}

				$AdminTablesFound = $false

				foreach ($ChildNode in $Script:PSMConfig.SelectNodes('//Config/AdminDatabase').ChildNodes) {
					if ($ChildNode.Name -in @('Statistics', 'Tests')) {
						foreach ($Item in $ChildNode.ChildNodes) {
							if ($DatabaseObject -is [Microsoft.SqlServer.Management.Smo.Database]) {
								if ($DatabaseObject.Tables[$Item.TableName, $AdminSchemaName] -is [Microsoft.SqlServer.Management.Smo.Table]) {
									$AdminTablesFound = $true
									$Value = $true
								} else {
									$Value = $false
								}
							} else {
								$Value = $false
							}

							$Output.$($ChildNode.Name) | Add-Member -MemberType NoteProperty -Name $Item.Name -Value $Value
						}
					}
				}

				if (-not $AdminTablesFound) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Maintenance tables not found.  Initialize maintenance database.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$AdminDatabaseName
					)
				}
			}

			$Output
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Update-MaintenanceDatabase {
	<#
	.SYNOPSIS
	Updates maintenance database to current version.
	.DESCRIPTION
	Updates maintenance database to current version.
	.PARAMETER SmoServerObject
	SQL Server Management Object.
	.PARAMETER Version
	Current Database Version.
	.EXAMPLE
	Update-MaintenanceDatabase -DatabaseObject $DatabaseObject -Version '1.0.0'
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low'
	)]

	[OutputType([void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[version]$Version
	)

	begin {
		try {
			if ($Version -gt $Script:PSMConfig.Config.Version) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database version is newer than module version. Please update the module.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidData,
					$Script:ConfigurationFile
				)
			}
		}
		catch {
			throw $_
		}

		$PSManifestFile = $PSCommandPath -replace '.psm1$', '.psd1'

		$PrivateData = (Import-PowerShellDataFile -LiteralPath $PSManifestFile).PrivateData

		$MaintenanceDatabaseDDL = $PrivateData.MaintenanceDatabaseDDL
	}

	process {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$AdminSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName

			$DatabaseObject = $SmoServerObject.Databases[$AdminDatabaseName]

			if ($Version -eq [version]'1.0.0') {
				$ParameterArray = @(
					$AdminSchemaName,
					$Script:PSMConfig.Config.AdminDatabase.DatabaseVersion.TableName,
					$Script:PSMConfig.Config.AdminDatabase.Statistics.Database.TableName
				)

				$SmoNonQueryParameters = @{
					DatabaseObject = $DatabaseObject
					SqlCommandText = [string]::Format($MaintenanceDatabaseDDL.v300, $ParameterArray)
					Confirm = $false
				}

				if ($PSCmdlet.ShouldProcess($AdminDatabaseName, 'Update maintenance database.')) {
					Invoke-SmoNonQuery @SmoNonQueryParameters
				}

				$Version = [version]'3.0.0'
			}

			if ($Version -eq [version]'3.0.0') {
				$ParameterArray = @(
					$AdminSchemaName,
					$Script:PSMConfig.Config.AdminDatabase.Statistics.CheckDB.TableName,
					$Script:PSMConfig.Config.AdminDatabase.DatabaseVersion.TableName
				)

				$SmoNonQueryParameters = @{
					DatabaseObject = $DatabaseObject
					SqlCommandText = [string]::Format($MaintenanceDatabaseDDL.v310, $ParameterArray)
					Confirm = $false
				}

				if ($PSCmdlet.ShouldProcess($AdminDatabaseName, 'Update maintenance database.')) {
					Invoke-SmoNonQuery @SmoNonQueryParameters
				}

				$Version = [version]'3.1.0'
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Update-PSMConfiguration {
	<#
	.SYNOPSIS
	Update module configuration file to the latest version.
	.DESCRIPTION
	Update module configuration file to the latest version.
	.PARAMETER DefaultConfiguration
	Default configuration XML document.
	.EXAMPLE
	$DefaultConfig = [xml](Get-Content -Raw -LiteralPath 'DefaultConfig.xml')
	Update-PSMConfiguration -DefaultConfig $DefaultConfig

	Updates the module configuration file to the latest version using the provided default configuration XML document.
	.NOTES
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[xml]$DefaultConfiguration
	)

	begin {
	}

	process {
		try {
			if ([version]$Script:PSMConfig.Config.Version -eq [version]'1.0.0') {
				$Script:PSMConfig.Config.Version = '2.0.0'

				$SmtpSettingsNode = $DefaultConfiguration.Config.SmtpSettings

				$SmtpSettingsNode.SmtpDeliveryMethod = $Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod
				$SmtpSettingsNode.PickupDirectory.Path = $Script:PSMConfig.Config.SMTPSettings.PickupDirectoryPath
				$SmtpSettingsNode.Network.SmtpServer = $Script:PSMConfig.Config.SMTPSettings.SmtpServer
				$SmtpSettingsNode.Network.SmtpPort = $Script:PSMConfig.Config.SMTPSettings.SmtpPort
				$SmtpSettingsNode.Network.UseTls = $Script:PSMConfig.Config.SMTPSettings.UseTls
				$SmtpSettingsNode.Network.SmtpAuthentication.Method = 'Anonymous'

				$OldSmtpSettingsNode = $Script:PSMConfig.SelectSingleNode('//Config/SmtpSettings')

				$NewSmtpSettingsNode = $Script:PSMConfig.ImportNode($SmtpSettingsNode, $true)

				[void]$Script:PSMConfig.Config.ReplaceChild($NewSmtpSettingsNode, $OldSmtpSettingsNode)
			}

			if ([version]$Script:PSMConfig.Config.Version -eq [version]'2.0.0') {
				$Script:PSMConfig.Config.Version = '2.1.0'

				$SmtpPasswordNode = $DefaultConfiguration.Config.SmtpSettings.Network.SmtpAuthentication.SmtpPassword

				$SmtpPasswordNode.EncryptedBase64String = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.EncryptedBase64String
				$SmtpPasswordNode.Thumbprint = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.Thumbprint

				$OldSmtpPasswordNode = $Script:PSMConfig.SelectSingleNode('//Config/SmtpSettings/Network/SmtpAuthentication/SmtpPassword')

				$NewSmtpPasswordNode = $Script:PSMConfig.ImportNode($SmtpPasswordNode, $true)

				[void]$Script:PSMConfig.Config.SmtpSettings.Network.SmtpAuthentication.ReplaceChild($NewSmtpPasswordNode, $OldSmtpPasswordNode)
			}

			if ([version]$Script:PSMConfig.Config.Version -eq [version]'2.1.0') {
				$Script:PSMConfig.Config.Version = '3.0.0'

				$ParentNode = $Script:PSMConfig.SelectSingleNode('//Config/AdminDatabase')

				$NewNode = $Script:PSMConfig.CreateElement('DatabaseVersion')
				$NewNode.SetAttribute('TableName', 'DatabaseVersion')

				[void]$ParentNode.InsertBefore($NewNode, $ParentNode.Statistics)
				#$ParentNode.AppendChild($NewNode)

				$SchemaNodes = $ParentNode.SelectNodes('//@SchemaName')

				$SchemaNames = $SchemaNodes.Value | Group-Object | Sort-Object Count -Descending

				if (@($SchemaNames).Count -gt 1) {
					Write-Warning -Message 'Statistics and Test tables are located in more than one schema.  Tables will need to be moved to the same schema and configuration adjusted as necessary.'
				}

				foreach ($SchemaNode in $SchemaNodes) {
					$SchemaNode.OwnerElement.RemoveAttribute($SchemaNode.Name)
				}

				$TargetSchemaName = $SchemaNames | Select-Object -ExpandProperty Name -First 1

				$ParentNode.SetAttribute('SchemaName', $TargetSchemaName)
			}

			if ([version]$Script:PSMConfig.Config.Version -eq [version]'3.0.0') {
				$Script:PSMConfig.Config.Version = '3.1.0'

				$ParentNode = $Script:PSMConfig.SelectSingleNode('//Config/AdminDatabase/Statistics')

				$NewNode = $Script:PSMConfig.CreateElement('CheckDB')
				$NewNode.SetAttribute('TableName', 'Statistics_CheckDB')
				$NewNode.SetAttribute('RetentionDays', '90')

				[void]$ParentNode.InsertBefore($NewNode, $ParentNode.ColumnStore)
			}

			$XmlWriterSettings = [System.Xml.XmlWriterSettings]::new()

			$XmlWriterSettings.Indent = $true
			$XmlWriterSettings.IndentChars = "`t"
			$XmlWriterSettings.OmitXmlDeclaration = $true

			$XmlWriter = [System.Xml.XmlWriter]::Create($Script:ConfigurationFile, $XmlWriterSettings)

			if ($PSCmdlet.ShouldProcess($Script:ConfigurationFile, 'Update configuration file.')) {
				$Script:PSMConfig.Save($XmlWriter)
			}
		}
		catch {
			throw $_
		}
		finally {
			if (Test-Path -Path Variable:\XmlWriter) {
				$XmlWriter.Flush()
				$XmlWriter.Close()
			}
		}
	}

	end {
	}
}
#EndRegion

#Region Functions
function Add-LogShippedDatabase {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([PSObject])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$PrimaryServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$SecondaryServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$PrimarySmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SecondarySmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$StagingPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$AvailabilityGroupName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Switch]$ConfigurationOnly
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $PrimaryServerInstance
					'DatabaseName' = 'master'
				}

				$PrimarySmoServer = Connect-SmoServer @SmoServerParameters

				$SmoServerParameters = @{
					'ServerInstance' = $SecondaryServerInstance
					'DatabaseName' = 'master'
				}

				$SecondarySmoServer = Connect-SmoServer @SmoServerParameters
			} else {
				$PrimarySmoServer = $PrimarySmoServerObject
				$SecondarySmoServer = $SecondarySmoServerObject
			}

			$TimeZoneInfo = Get-SqlServerTimeZone -SmoServerObject $PrimarySmoServer

			[System.IO.DirectoryInfo]$BackupPath = $PrimarySmoServer.Settings.BackupDirectory

			if ($PrimarySmoServer.HostPlatform -eq 'Windows') {
				if ([Environment]::MachineName -ne $PrimarySmoServer.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						if (-not $([System.Uri]$BackupPath.FullName).IsUnc) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Local backup paths are not supported for remote SQL instances.'),
								'1',
								[System.Management.Automation.ErrorCategory]::NotImplemented,
								$BackupPath
							)
						}
					} else {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Backup of SQL Server on Windows from non-Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					}
				}
			} else {
				if ([Environment]::MachineName -ne $PrimarySmoServer.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Backup of SQL Server on Linux from Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					} else {
						if (-not $(Test-Path -LiteralPath $BackupPath -PathType Container)) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Backup path must be mounted on local file system.'),
								'1',
								[System.Management.Automation.ErrorCategory]::ObjectNotFound,
								$BackupPath
							)
						}
					}
				}
			}

			$RetainMinutes = ($PrimarySmoServer.Configuration.MediaRetention.RunValue + 10) * 1440
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\PrimarySmoServer) {
					if ($PrimarySmoServer -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $PrimarySmoServer
					}
				}

				if (Test-Path -Path Variable:\SecondarySmoServer) {
					if ($SecondarySmoServer -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SecondarySmoServer
					}
				}
			}

			throw $_
		}

		$Query_LSPrimary = "DECLARE @LS_Add_RetCode int
			,	@LS_BackupJobId uniqueidentifier
			,	@LS_PrimaryId uniqueidentifier
			,	@SP_Add_RetCode int;

			EXEC @SP_Add_RetCode = master.dbo.sp_add_log_shipping_primary_database
				@database = N'{0}'
			,	@backup_directory = N'{1}'
			,	@backup_share = N'{1}'
			,	@backup_job_name = N'LSBackup_{0}'
			,	@backup_retention_period = {3}
			,	@backup_compression = 2
			,	@backup_threshold = 30
			,	@threshold_alert_enabled = 1
			,	@history_retention_period = {3}
			,	@backup_job_id = @LS_BackupJobId OUTPUT
			,	@primary_id = @LS_PrimaryId OUTPUT
			,	@overwrite = 1;

			EXEC msdb.dbo.sp_delete_job
				@job_id = @LS_BackupJobId
			,	@delete_unused_schedule = 1;

			EXEC master.dbo.sp_add_log_shipping_alert_job;

			EXEC master.dbo.sp_add_log_shipping_primary_secondary
				@primary_database = N'{0}'
			,	@secondary_server = N'{2}'
			,	@secondary_database = N'{0}_LS'
			,	@overwrite = 1;"

		$Query_LSSecondary = "ALTER SERVER ROLE [dbcreator] ADD MEMBER [srvDB_Owner];

			DECLARE @backupFile AS nvarchar(4000);

			EXECUTE AS login = 'srvDB_Owner';

			{4}

			REVERT;

			ALTER SERVER ROLE [dbcreator] DROP MEMBER [srvDB_Owner];

			DECLARE @LS_Secondary__CopyJobId AS uniqueidentifier
			,	@LS_Secondary__RestoreJobId AS uniqueidentifier
			,	@LS_Secondary__SecondaryId AS uniqueidentifier
			,	@LS_Add_RetCode AS int;

			EXEC @LS_Add_RetCode = master.dbo.sp_add_log_shipping_secondary_primary
				@primary_server = N'{2}'
			,	@primary_database = N'{0}'
			,	@backup_source_directory = N'{3}'
			,	@backup_destination_directory = N'{1}'
			,	@copy_job_name = N'LSCopy_{2}_{0}'
			,	@restore_job_name = N'LSRestore_{2}_{0}'
			,	@file_retention_period = 1440
			,	@overwrite = 1
			,	@copy_job_id = @LS_Secondary__CopyJobId OUTPUT
			,	@restore_job_id = @LS_Secondary__RestoreJobId OUTPUT
			,	@secondary_id = @LS_Secondary__SecondaryId OUTPUT;

			IF (@@ERROR = 0 AND @LS_Add_RetCode = 0)
			BEGIN
				EXEC msdb.dbo.sp_delete_job
					@job_id = @LS_Secondary__CopyJobId
				,	@delete_unused_schedule = 1;

				EXEC msdb.dbo.sp_delete_job
					@job_id = @LS_Secondary__RestoreJobId
				,	@delete_unused_schedule = 1;
			END

			DECLARE @LS_Add_RetCode2 int;

			IF (@@ERROR = 0 AND @LS_Add_RetCode = 0)
			BEGIN
				EXEC @LS_Add_RetCode2 = master.dbo.sp_add_log_shipping_secondary_database
					@secondary_database = N'{0}_LS'
				,	@primary_server = N'{2}'
				,	@primary_database = N'{0}'
				,	@restore_delay = 0
				,	@restore_mode = 1
				,	@disconnect_users = 1
				,	@restore_threshold = 120
				,	@threshold_alert_enabled = 1
				,	@history_retention_period	= 43200
				,	@overwrite = 1;
			END

			IF (@@ERROR = 0 AND @LS_Add_RetCode = 0)
			BEGIN
				UPDATE msdb.dbo.log_shipping_secondary
				SET last_copied_file = N'{5}'
				,	last_copied_date = GETDATE()
				WHERE secondary_id = @LS_Secondary__SecondaryId
					AND LEN('{5}') > 0;

				UPDATE msdb.dbo.log_shipping_monitor_secondary
				SET last_copied_file = N'{5}'
				,	last_copied_date = GETDATE()
				,	last_copied_date_utc = GETUTCDATE()
				WHERE secondary_id = @LS_Secondary__SecondaryId
					AND LEN('{5}') > 0;
			END"

		if (-not $PSBoundParameters.ContainsKey('ConfigurationOnly')) {
			$ConfigurationOnly = $false
		}

		#$SqlServerModuleVersion = ((Get-Command Restore-SqlDatabase).ImplementingType.Assembly.GetReferencedAssemblies() | Where-Object { $_.Name -eq 'Microsoft.SqlServer.SmoExtended' }).Version.ToString()
		#$AssemblySqlServerSmoExtendedFullName = 'Microsoft.SqlServer.SmoExtended, Version=$SqlServerModuleVersion, Culture=neutral, PublicKeyToken=89845dcd8080cc91'

		$ProgressParameters = @{
			'Id' = 0
			'Activity' = 'Add Log Shipping database'
			'Status' = [string]::Format('Database {0} of {1}', 0, $DatabaseName.Count)
			'CurrentOperation' = ''
			'PercentComplete' = 0
		}

		if ($ConfigurationOnly) {
			[int]$TotalSubSteps = 1
		} else {
			[int]$TotalSubSteps = 6
		}
	}

	process {
		try {
			foreach ($Database in $DatabaseName) {
				$ProgressParameters.Activity = [string]::Format('Database: {0}', $Database)
				$ProgressParameters.Status = [string]::Format('Database {0} of {1}', $DatabaseName.IndexOf($Database) + 1, $DatabaseName.Count)
				$ProgressParameters.CurrentOperation = [string]::Format('Add Log Shipping to database: {0}', $Database)
				$ProgressParameters.PercentComplete = $DatabaseName.IndexOf($Database) / $DatabaseName.Count * 100

				Write-Verbose $ProgressParameters.CurrentOperation
				Write-Progress @ProgressParameters

				[int]$CurrentSubStep = 0

				$ProgressParameters1 = @{
					'Id' = 1
					'ParentID' = 0
					'Activity' = 'Log Shipping database'
					'Status' = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
					'CurrentOperation' = ''
					'PercentComplete' = ($CurrentSubStep - 1)/$TotalSubSteps * 100
				}

				$CurrentSubStep++
				$ProgressParameters1.Activity = [string]::Format('Database: {0}', $Database)
				$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
				$ProgressParameters1.CurrentOperation = [string]::Format('Database: {0}', $Database)
				$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

				Write-Progress @ProgressParameters1

				try {
					$DatabaseObject = $PrimarySmoServer.Databases[$Database]

					if ($null -eq $DatabaseObject) {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Database not found.'),
							'1',
							[System.Management.Automation.ErrorCategory]::ObjectNotFound,
							$Database
						)
					}

					if ($DatabaseObject.RecoveryModel -ne 'Full') {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Primary database must be in Full recovery mode.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidOperation,
							$DatabaseObject
						)
					}

					if ($PrimarySmoServer.IsHadrEnabled -and [string]::IsNullOrEmpty($DatabaseObject.AvailabilityGroupName)) {
						$BackupChildPath = Invoke-ReplaceInvalidCharacter -InputString $([string]::Format('{0}.{1}', $DatabaseObject.Name, $PrimarySmoServer.NetName))
					} else {
						$BackupChildPath = Invoke-ReplaceInvalidCharacter -InputString $DatabaseObject.name
					}

					$PrimaryBackupPath = Join-Path -Path $BackupPath -ChildPath $BackupChildPath

					if ($ConfigurationOnly -eq $false) {
						if ($SecondarySmoServer.Databases.Name -contains "$($Database)_LS") {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New("Database $($Database)_LS already exists on $SecondaryServerInstance."),
								'1',
								[System.Management.Automation.ErrorCategory]::ResourceExists,
								"$($Database)_LS"
							)
						}

						#Region Gather backup information
						$CurrentSubStep++
						$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
						$ProgressParameters1.CurrentOperation = 'Gathering Backup Information'
						$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

						Write-Verbose $ProgressParameters1.CurrentOperation
						Write-Progress @ProgressParameters1

						$DatabaseRecoveryParameters = @{
							'SmoServerObject' = $PrimarySmoServer
							'BackupPath' = $BackupPath
							'DatabaseName' = $Database
							'LastDatabaseBackup' = $true
							'TimeZoneId' = $TimeZoneInfo.Id
						}

						try {
							$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters -RecoveryDateTime $([DateTime]::Now)
						}
						catch {
							$DatabaseRecovery = $null

							Write-Verbose 'No suitable backup found.'
						}

						if ($null -eq $DatabaseRecovery) {
							Invoke-SqlInstanceBackup -ServerInstance $PrimaryServerInstance -DatabaseName $Database -BackupType Full

							$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters -RecoveryDateTime $([DateTime]::Now) -TimeZoneId $TimeZoneInfo.Id
						} elseif ($DatabaseRecovery.where({$_.BackupType -eq 'Database'}).RecoveryModel -ne 'FULL') {
							Invoke-SqlInstanceBackup -ServerInstance $PrimaryServerInstance -DatabaseName $Database -BackupType Full

							$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters -RecoveryDateTime $([DateTime]::Now) -TimeZoneId $TimeZoneInfo.Id
						} else {
							if ($DatabaseRecovery.where({$_.BackupType -eq 'Database Differential'}).Count -gt 0) {
								if ($DatabaseRecovery.where({$_.BackupType -eq 'Database Differential'}).RecoveryModel -ne 'FULL') {
									Invoke-SqlInstanceBackup -ServerInstance $PrimaryServerInstance -DatabaseName $Database -BackupType Full

									$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters -RecoveryDateTime $([DateTime]::Now) -TimeZoneId $TimeZoneInfo.Id
								}
							}
						}

						$LastBackupFinishDate = $($DatabaseRecovery.BackupFinishDate | Measure-Object -Maximum).Maximum
						$LastBackupFile = $DatabaseRecovery.where({$_.BackupFinishDate -eq $LastBackupFinishDate})

						$LastBackupDateString = $LastBackupFile.BackupFileName.BaseName.Substring($LastBackupFile.BackupFileName.BaseName.Length - 14, 14)
						$LastBackupDate = [DateTimeOffset]::ParseExact($LastBackupDateString, 'yyyyMMddHHmmss', $null, [System.Globalization.DateTimeStyles]::AssumeUniversal)

						[SqlServerMaintenance.BackupFileInfo[]]$TransactionLogBackups = (Get-SqlBackupFile -Path $PrimaryBackupPath -BackupType log).where({$_.BackupDate -ge $LastBackupDate})
						#EndRegion
					}

					#Region Add log shipping primary database
					$CurrentSubStep++
					$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
					$ProgressParameters1.CurrentOperation = 'Add Log Shipping Primary Database'
					$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

					Write-Verbose $ProgressParameters1.CurrentOperation
					Write-Progress @ProgressParameters1

					$SqlCommandText = [string]::Format($Query_LSPrimary, $Database, $PrimaryBackupPath, $SecondaryServerInstance, $RetainMinutes)

					if ($PSCmdlet.ShouldProcess($PrimaryServerInstance, 'Add Log Shipping Primary')) {
						[void](Invoke-SqlClientNonQuery -ServerInstance $PrimaryServerInstance -DatabaseName master -SqlCommandText $SqlCommandText -CommandTimeout 60)
					}
					#EndRegion

					if ($ConfigurationOnly -eq $false) {
						#Region Stage Backup Files
						$CurrentSubStep++
						$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
						$ProgressParameters1.CurrentOperation = 'Stage Database Backup Files'
						$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

						Write-Verbose $ProgressParameters1.CurrentOperation
						Write-Progress @ProgressParameters1

						$StagingChildPath = Invoke-ReplaceInvalidCharacter -InputString $Database

						$DatabaseStagingPath = Join-Path2 -Path $StagingPath -ChildPath $StagingChildPath

						if (-not $(Test-Path -Path $DatabaseStagingPath -PathType Container)) {
							[void][System.IO.Directory]::CreateDirectory($DatabaseStagingPath)
						}

						foreach ($Item in $DatabaseRecovery) {
							$DestinationFile = Join-Path2 -Path $DatabaseStagingPath -ChildPath $Item.BackupFileName.Name

							Write-Verbose "FileName: $($Item.BackupFileName.Name)"

							[System.IO.File]::Copy($Item.BackupFileName, $DestinationFile, $true)
						}

						if ($TransactionLogBackups.Count -gt 0) {
							foreach ($TransactionLogBackup in $TransactionLogBackups) {
								$DestinationFile = Join-Path2 -Path $DatabaseStagingPath -ChildPath $TransactionLogBackup.Name

								Write-Verbose "FileName: $($TransactionLogBackup.Name)"

								[System.IO.File]::Copy($TransactionLogBackup.FullName, $DestinationFile, $true)
							}
						}
						#EndRegion

						#Region Add log shipping secondary database
						$CurrentSubStep++
						$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
						$ProgressParameters1.CurrentOperation = 'Add Log Shipping Secondary Database'
						$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

						Write-Verbose $ProgressParameters1.CurrentOperation
						Write-Progress @ProgressParameters1

						$SqlBackupFiles = Get-SqlBackupFile -Path $DatabaseStagingPath

						$DatabaseRecoveryParameters = @{
							'SmoServerObject' = $SecondarySmoServer
							'BackupFileInfo' = $SqlBackupFiles
							'NewDatabaseName' = "$($Database)_LS"
							'SkipLogChainCheck' = $true
							'TimeZoneId'  = $TimeZoneInfo.Id
							'LastDatabaseBackup' = $true
							'NoRecovery' = $true
						}

						$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters

						if ($SqlBackupFiles.where({$_.BackupType -eq 'log'}).Count -gt 0) {
							$LastTransactionLogBackupDate = ($SqlBackupFiles.where({$_.BackupType -eq 'log'}).BackupDate | Measure-Object -Maximum).Maximum
							$LastTransactionLogBackup = $SqlBackupFiles.where({$_.BackupDate -eq $LastTransactionLogBackupDate -and $_.BackupType -eq 'log'}).FullName
						} else {
							$LastTransactionLogBackup = ''
						}

						if ($PSBoundParameters.ContainsKey('AvailabilityGroupName')) {
							$FormatStringArray = @(
								$Database,
								(Join-Path -Path $StagingPath -ChildPath $Database),
								$AvailabilityGroupName,
								$PrimaryBackupPath,
								($DatabaseRecovery.RestoreDML -join "`r`n"),
								$LastTransactionLogBackup
							)
						} else {
							$FormatStringArray = @(
								$Database,
								(Join-Path -Path $StagingPath -ChildPath $Database),
								$PrimaryServerInstance,
								$PrimaryBackupPath,
								($DatabaseRecovery.RestoreDML -join "`r`n"),
								$LastTransactionLogBackup
							)
						}

						$SqlCommandText = [string]::Format($Query_LSSecondary, $FormatStringArray)

						if ($PSCmdlet.ShouldProcess($PrimaryServerInstance, 'Add Log Shipping Secondary')) {
							[void](Invoke-SqlClientNonQuery -ServerInstance $SecondaryServerInstance -DatabaseName master -SqlCommandText $SqlCommandText -CommandTimeout 0)
						}
						#EndRegion

						#Region Perform initial log shipping restore
						$CurrentSubStep++
						$ProgressParameters1.Status = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
						$ProgressParameters1.CurrentOperation = 'Perform initial log shipping restore'
						$ProgressParameters1.PercentComplete = ($CurrentSubStep - 1) / $TotalSubSteps * 100

						Write-Verbose $ProgressParameters1.CurrentOperation
						Write-Progress @ProgressParameters1

						if ($TransactionLogBackups.Count -gt 0) {
							Invoke-LogShipping -ServerInstance $SecondaryServerInstance -DatabaseName $Database -LSOperation Restore -VerboseLevel 2
						}
						#EndRegion
					}
				}
				catch {
					$PSCmdlet.WriteError($_)
				}
				finally {
					Write-Progress -Id 1 -Activity "Database: $Database" -Completed
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			Write-Progress -Id 0 -Activity 'Log Shipping database' -Completed

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $PrimarySmoServer
				Disconnect-SmoServer -SmoServerObject $SecondarySmoServer
			}
		}
	}

	end {
	}
}

function Checkpoint-SqlDatabaseSnapshot {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.DatabaseSnapshot])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseSnapshotName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$DatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $DatabaseName
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$DDLFormatString = 'USE master;
		CREATE DATABASE [{0}]
		ON
			{1}
		AS SNAPSHOT OF [{2}];'
		$LogicalFileNameFormatString = "(NAME = {0}, FILENAME = '{1}.ss')"
	}

	process {
		try {
			$LogicalFileList = [System.Collections.Generic.List[string]]::New()

			foreach ($DataFile in $DatabaseObject.FileGroups.Files) {
				[System.IO.FileInfo]$FileName = $DataFile.FileName
				$SnapshotFileName = Join-Path2 -Path $FileName.DirectoryName -ChildPath $([string]::Concat($DatabaseSnapshotName, '_', $FileName.BaseName))
				$LogicalFileList.Add([string]::Format($LogicalFileNameFormatString, $DataFile.Name, $SnapshotFileName))
			}

			$SnapshotDDL = [string]::Format($DDLFormatString, $DatabaseSnapshotName, [string]::Join("`n,`t", $LogicalFileList), $DatabaseName)

			if ($PSCmdlet.ShouldProcess($DatabaseSnapshotName, 'Create Database Snapshot')) {
				[void]$(Invoke-SqlClientNonQuery -SqlConnection $SmoServerObject.ConnectionContext.SqlConnectionObject -SqlCommandText $SnapshotDDL -CommandTimeout 0)

				$SmoServerObject.Databases.Refresh()

				Get-SqlDatabaseSnapshot -SmoServerObject $SmoServerObject -DatabaseSnapshotName $DatabaseSnapshotName
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Find-OrphanedDatabasePhysicalFile {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.OrphanedDatabasePhysicalFile])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$ScriptBlock = {
			param($Path)

			$FileInfo = [System.IO.FileInfo[]][System.IO.Directory]::GetFiles($Path)

			$FileInfo.Where({$_.Extension -ne '.cer'})
		}
	}

	process {
		try {
			$Databases = $SmoServerObject.Databases.where({$_.Status -eq 'Normal'})

			if ($SmoServerObject.Databases.where({$_.Status -ne 'Normal'}).Count -gt 0) {
				Write-Warning 'Offline databases exists.  Results will include files from offline databases.'
			}

			$SqlFileList = [System.Collections.Generic.List[string]]::New()

			$SqlFileList.AddRange([string[]]$Databases.FileGroups.Files.FileName)
			$SqlFileList.AddRange([string[]]$Databases.LogFiles.FileName)

			$Paths = @(
				$SmoServerObject.DefaultFile
				$SmoServerObject.DefaultLog
				$SmoServerObject.MasterDBLogPath
				$SmoServerObject.MasterDBPath
			)

			$PathList = [System.Collections.Generic.List[string]]::New()

			foreach ($Path in $Paths) {
				if (-not $PathList.Contains($Path.Trim('\'))) {
					$PathList.Add($Path.Trim('\'))
				}
			}

			foreach ($Path in $SmoServerObject.Databases.PrimaryFilePath) {
				if (-not $PathList.Contains($Path.Trim('\'))) {
					$PathList.Add($Path.Trim('\'))
				}
			}

			if ($SmoServerObject.NetName -ne [System.Net.Dns]::GetHostName()) {
				$PSSession = New-PSSession -ComputerName $SmoServerObject.Information.FullyQualifiedNetName
			}

			$PhysicalFileList = [System.Collections.Generic.List[string]]::New()

			foreach ($Path in $PathList) {
				$CommandParameters = @{
					ScriptBlock = $ScriptBlock
					ArgumentList = @($Path)
				}

				if ($SmoServerObject.NetName -ne [System.Net.Dns]::GetHostName()) {
					$CommandParameters.Add('Session', $PSSession)
				}

				$Files = Invoke-Command @CommandParameters

				$PhysicalFileList.AddRange([string[]]$Files.FullName)
			}

			$PhysicalFileList.Sort()

			foreach ($File in $PhysicalFileList) {
				if ($File -notin $SqlFileList) {
					[SqlServerMaintenance.OrphanedDatabasePhysicalFile]::New($File)
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}

			if (Test-Path -Path Variable:\PSSession) {
				if ($PSSession -is [System.Management.Automation.Runspaces.PSSession]) {
					Remove-PSSession -Session $PSSession
				}
			}
		}
	}

	end {
	}
}

function Find-OrphanedDatabaseUser {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.OrphanedDatabaseUser])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Logins.Refresh()
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}
	}

	process {
		try {
			if (-not $PSBoundParameters.ContainsKey('DatabaseName')) {
				$DatabaseName = $SmoServerObject.Databases.Name
			}

			foreach ($Database in $DatabaseName) {
				$DatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $Database

				$DatabaseObject.Refresh()

				if ($DatabaseObject.Status -ne 'Normal') {
					$PSCmdlet.WriteError(
						[System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Database is not online.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidOperation,
							$Database
						)
					)

					continue
				}

				$DatabaseObject.Users.Refresh()

				$DatabaseUsers = $DatabaseObject.Users.where({$_.Name -eq 'dbo' -or ($_.IsSystemObject -eq $false -and $_.AuthenticationType -NotIn @('Database', 'None'))})

				foreach ($DatabaseUser in $DatabaseUsers) {
					$OrphanedDatabaseUser = [SqlServerMaintenance.OrphanedDatabaseUser]::New($DatabaseUser)

					$OrphanedDatabaseUser.AuthenticationType = $DatabaseUser.AuthenticationType
					$OrphanedDatabaseUser.LoginType = $DatabaseUser.LoginType

					$Login = $SmoServerObject.Logins.where({[System.BitConverter]::ToString($_.Sid).Replace('-', '') -eq $OrphanedDatabaseUser.SidString})

					if ($Login.Count -eq 0) {
						$OrphanedDatabaseUser
					} else {
						$OrphanedDatabaseUser.LoginName = $Login.Name

						if ($DatabaseUser.Name -ne 'dbo' -and $DatabaseUser.Name -ne $Login.Name) {
							$OrphanedDatabaseUser
						}
					}
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-DatabasePrimaryFile {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'None',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.DatabasePrimaryFile])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1, 128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.IO.FileInfo][TransformPath()]$MDFPath
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName 'master'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}

			throw $ErrorRecord
		}

		$CheckPrimaryFileFormatString = "DBCC CHECKPRIMARYFILE(N'{0}', {1}) WITH NO_INFOMSGS;"
	}

	process {
		try {
			#Region Test for Primary Database File
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommandText' = [string]::Format($CheckPrimaryFileFormatString, $MDFPath, 0)
				'OutputAs' = 'DataTable'
			}

			$SqlClientDataSet = Get-SqlClientDataSet @SqlClientDataSetParameters

			if ($SqlClientDataSet.IsMDF -eq 0) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('File is not a primary database file.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$MDFPath
				)
			}
			#EndRegion

			#Region Database Information
			$SqlClientDataSetParameters.SqlCommandText = [string]::Format($CheckPrimaryFileFormatString, $MDFPath, 2)

			$DataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			$DatabasePrimaryFile = [SqlServerMaintenance.DatabasePrimaryFile]@{
				DatabaseName = $DataTable.Rows.where({$_.property -eq 'Database name'}).value
				DatabaseVersion = $DataTable.Rows.where({$_.property -eq 'Database version'}).value
				Collation = $DataTable.Rows.where({$_.property -eq 'Collation'}).value
			}

			$SqlClientDataSetParameters.SqlCommandText = [string]::Format($CheckPrimaryFileFormatString, $MDFPath, 3)

			$DataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			$LogicalFiles = [System.Collections.Generic.List[SqlServerMaintenance.DatabasePrimaryLogicalFile]]::New()

			foreach ($Row in $DataTable.Rows) {
				$LogicalFile = [SqlServerMaintenance.DatabasePrimaryLogicalFile]::New()

				foreach ($ColumnName in $DataTable.Columns.ColumnName) {
					if ($Row.$ColumnName -isnot [System.DBNull]) {
						if ($ColumnName -eq 'name') {
							$LogicalFile.LogicalFileName = $Row.name.Trim()
						} elseif ($ColumnName -eq 'filename') {
							$LogicalFile.FileName = $Row.filename.Trim()
						} else {
							$LogicalFile.$ColumnName = $Row.$ColumnName
						}
					}
				}

				$LogicalFiles.Add($LogicalFile)
			}

			$DatabasePrimaryFile.LogicalFile = $LogicalFiles
			#EndRegion

			$DatabasePrimaryFile
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Get-DatabaseRecovery {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'None',
		DefaultParameterSetName = 'ServerInstanceWithStopAt'
	)]

	[OutputType([SqlServerMaintenance.Restore])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceBackupFileInfo'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[ValidateLength(1, 128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerBackupFileInfo'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ArgumentCompleter([ModuleArgumentCompleter])]
		[string]$TimeZoneId,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$BackupPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopAt'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopAt'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[System.IO.FileInfo[]]$Exclude,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[ValidateLength(1, 128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1, 128)]
		[string]$NewDatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopAt'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopAt'
		)]
		[ValidateScript({
			if (-not $($_ -le [System.DateTimeOffset]::Now)) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[System.ArgumentException]::New('Date and time must be in the past.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$_
				)
			}
			return $true
		})]
		[System.DateTimeOffset]$RecoveryDateTime,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$LastDatabaseBackup,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$Stats = 5,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$Replace,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[ValidateLength(1, 128)]
		[string]$StopBeforeMark,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceWithStopBeforeMark'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerWithStopBeforeMark'
		)]
		[ValidateScript({
			if (-not $($_ -le [System.DateTimeOffset]::Now)) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[System.ArgumentException]::New('Date and time must be in the past.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$_
				)
			}
			return $true
		})]
		[System.DateTimeOffset]$MarkDateTime,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceBackupFileInfo'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerBackupFileInfo'
		)]
		[SqlServerMaintenance.BackupFileInfo[]]$BackupFileInfo,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstanceBackupFileInfo'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerBackupFileInfo'
		)]
		[switch]$SkipLogChainCheck,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$NoRecovery
	)

	begin {
		try {
			$BackupFileInfoParameterSets = @('ServerInstanceBackupFileInfo', 'SmoServerBackupFileInfo')
			$SmoParameterSets = @('SmoServerBackupFileInfo', 'SmoServerWithStopAt', 'SmoServerWithStopBeforeMark')
			$StopBeforeMarkParameterSets = @('ServerInstanceWithStopBeforeMark', 'SmoServerWithStopBeforeMark')
			$StopAtParameterSets = @('ServerInstanceWithStopAt', 'SmoServerWithStopAt')

			if ($PSCmdlet.ParameterSetName -NotIn $SmoParameterSets) {
				$SmoServerObject = Connect-SmoServer -ServerInstance $ServerInstance -DatabaseName master
			}

			if ($PSCmdlet.ParameterSetName -in $StopBeforeMarkParameterSets) {
				$RecoveryDateTime = $MarkDateTime
			}

			if ($PSCmdlet.ParameterSetName -in $BackupFileInfoParameterSets) {
				$DatabaseBackupPath = Split-Path -LiteralPath $BackupFileInfo[0].FullName
				[System.DateTimeOffset]$RecoveryDateTime = [DateTime]::Now
			} else {
				$PathParameters = @{
					'Path' = (Resolve-Path -Path $BackupPath).ProviderPath
					'ChildPath' = Invoke-ReplaceInvalidCharacter -InputString $DatabaseName
					'ErrorAction' = 'Stop'
				}

				$DatabaseBackupPath = (Resolve-Path -Path (Join-Path2 @PathParameters)).ProviderPath
			}

			if ($PSBoundParameters.ContainsKey('TimeZoneId')) {
				$TimeZoneInfo = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
			} else{
				$TimeZoneInfo = Get-SqlServerTimeZone -SmoServerObject $SmoServerObject
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -NotIn $SmoParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$SortPropertyArray = @(
			@{Expression='BackupDate'; Descending=$true},
			@{Expression='SequenceNumber'; Ascending=$true}
		)

		[int]$CurrentStep = 0

		if ($LastDatabaseBackup) {
			[int]$TotalSteps = 2
		} else {
			[int]$TotalSteps = 3
		}

		$ProgressParameters = @{
			'Id' = 0
			'Activity' = 'Building Database Recovery'
			'Status' = [string]::Format('Step {0} of {1}', $CurrentStep, $TotalSteps)
			'CurrentOperation' = ''
			'PercentComplete' = 0
		}

		$RestoreList = [System.Collections.Generic.List[PsCustomObject]]::New()
	}

	process {
		try {
			#Region Build Full Backup Restore
			$CurrentStep++
			$ProgressParameters.Status = [string]::Format('Step {0} of {1}', $CurrentStep, $TotalSteps)
			$ProgressParameters.CurrentOperation = 'Getting Full backup files'
			$ProgressParameters.PercentComplete = ($CurrentStep - 1) / $TotalSteps * 100

			Write-Verbose $ProgressParameters.CurrentOperation
			Write-Progress @ProgressParameters

			if ($PSCmdlet.ParameterSetName -In $BackupFileInfoParameterSets) {
				$FullBackups = $BackupFileInfo.where({$_.Extension -eq '.bak'}) | Sort-Object -Property $SortPropertyArray
			} else {
				$SqlBackupFileParameters = @{
					'Path' = $DatabaseBackupPath
					'BackupType' = 'full'
				}

				if ($PSBoundParameters.ContainsKey('Exclude')) {
					$SqlBackupFileParameters.Add('Exclude', $Exclude)
				}

				$FullBackups = $(Get-SqlBackupFile @SqlBackupFileParameters).where({$_.BackupDate -lt $RecoveryDateTime}) | Sort-Object -Property $SortPropertyArray
			}

			$FullBackupGroups = $FullBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

			foreach ($FullBackup in $FullBackupGroups) {
				try {
					$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($FullBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
				}
				catch {
					Write-Verbose "Unable to read backup header.  Skipping file $(@($FullBackup.Group.FullName)[0])."

					continue
				}

				if ($FullBackupHeader.BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader.BackupTypeDescription) {
					Write-Verbose "Incomplete backup found in $(@($FullBackup.Group.FullName)[0]) at position $($FullBackupHeader.Position)"

					continue
				}

				if ($($FullBackupHeader | Measure-Object).Count -gt 1) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Multiple backups in backup file is not supported'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidOperation,
						@($FullBackup.Group.FullName)[0]
					)
				}

				if ($FullBackupHeader.IsCopyOnly) {
					$FullBackupHeader = $null
					$LastFullBackup = $null
				} else {
					$LastFullBackup = $FullBackup

					break
				}
			}

			if ($null -eq $FullBackups -or $null -eq $LastFullBackup) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('No suitable Full Backup found.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$DatabaseBackupPath
				)
			}

			$RestoreOptions = [System.Collections.Generic.List[string]]@(
				[string]::Format('FILE = {0}', $FullBackupHeader.Position),
				[string]::Format('STATS = {0}', $Stats),
				'NORECOVERY'
			)

			if ($PSBoundParameters.ContainsKey('Replace')) {
				[void]$RestoreOptions.Add('REPLACE')
			}

			if ($PSBoundParameters.ContainsKey('NewDatabaseName')) {
				$EscapedDatabaseName = Invoke-ReplaceInvalidCharacter -InputString $NewDatabaseName

				$BackupFileList = Get-SmoBackupFileList -DatabaseBackupPath $LastFullBackup.Group[0].FullName -SmoServerObject $SmoServerObject

				$FileGroupObjectGroups = $BackupFileList.where({$_.IsPresent}) | Group-Object -Property FileGroupName

				foreach ($FileGroupObjectGroup in $FileGroupObjectGroups) {
					$i = 0

					foreach ($LogicalFile in $FileGroupObjectGroup.Group) {
						$i++

						[System.IO.FileInfo]$PhysicalFile = $LogicalFile.PhysicalName

						$JoinPathParameters = @{}

						switch ($LogicalFile.Type) {
							'D' {
								if (Test-Path -Path $PhysicalFile.Directory.FullName) {
									$JoinPathParameters.Add('Path', $PhysicalFile.Directory.FullName)
								} else {
									$JoinPathParameters.Add('Path', $SmoServerObject.DefaultFile)
								}

								if ($FileGroupObjectGroup.Count -gt 1) {
									$LogicalFileNumber = $i
								} else {
									$LogicalFileNumber = $null
								}

								if ($LogicalFile.FileGroupName -eq 'PRIMARY') {
									$JoinPathParameters.Add('ChildPath', [string]::Format('{0}{1}{2}', $EscapedDatabaseName, $LogicalFileNumber, $PhysicalFile.Extension))
								} else {
									$JoinPathParameters.Add('ChildPath', [string]::Format('{0}_{1}{2}{3}', $EscapedDatabaseName, $(Invoke-ReplaceInvalidCharacter -InputString $LogicalFile.FileGroupName), $LogicalFileNumber, $PhysicalFile.Extension))
								}
							}
							'L' {
								if (Test-Path -Path $PhysicalFile.Directory.FullName) {
									$JoinPathParameters.Add('Path', $PhysicalFile.Directory.FullName)
								} else {
									$JoinPathParameters.Add('Path', $SmoServerObject.DefaultLog)
								}

								$JoinPathParameters.Add('ChildPath', [string]::Format('{0}_log{1}', $EscapedDatabaseName, $PhysicalFile.Extension))
							}
							'S' {
								if (Test-Path -Path $PhysicalFile.Directory.FullName) {
									$JoinPathParameters.Add('Path', $PhysicalFile.Directory.FullName)
								} else {
									$JoinPathParameters.Add('Path', $SmoServerObject.DefaultFile)
								}

								$JoinPathParameters.Add('ChildPath', [string]::Format('{0}_{1}_{2}', $EscapedDatabaseName, $(Invoke-ReplaceInvalidCharacter -InputString $LogicalFile.FileGroupName), $(Invoke-ReplaceInvalidCharacter -InputString $LogicalFile.LogicalName)))

								if ($JoinPathParameters.Path.Length + $JoinPathParameters.ChildPath.Length + 1 -gt 160) {
									$JoinPathParameters.ChildPath = [string]::Format('{0}_{1}', $EscapedDatabaseName, [Guid]::NewGuid().ToString('N'))

									if ($JoinPathParameters.Path.Length + $EscapedDatabaseName.Length + 37 -gt 160) {
										$JoinPathParameters.ChildPath = $JoinPathParameters.ChildPath.SubString(0, 159 - $JoinPathParameters.Path.Length)
									}
								}
							}
							Default {
								throw [System.Management.Automation.ErrorRecord]::New(
									[Exception]::New('Logical file type not supported.'),
									'1',
									[System.Management.Automation.ErrorCategory]::NotImplemented,
									$LogicalFile.Type
								)
							}
						}

						$NewPhysicalFileName = Join-Path2 @JoinPathParameters

						[void]$RestoreOptions.Add([string]::Format("MOVE '{0}' TO '{1}'", $LogicalFile.LogicalName, $NewPhysicalFileName))
					}
				}
			} else {
				if ($PSBoundParameters.ContainsKey('DatabaseName')) {
					$NewDatabaseName = $DatabaseName
				} else {
					$NewDatabaseName = $FullBackupHeader.DatabaseName
				}
			}

			if ($null -eq $FullBackupHeader.TimeZone) {
				$TimeSpan = $TimeZoneInfo.GetUtcOffset($FullBackupHeader.BackupStartDate)
			} else {
				$TimeSpan = [System.TimeSpan]::New(0, $FullBackupHeader.TimeZone, 0)
			}

			$RestoreList.Add($([PsCustomObject]@{
				'DatabaseName' = $NewDatabaseName
				'BackupDatabaseName' = $FullBackupHeader.DatabaseName
				'DatabaseGUID' = $FullBackupHeader.BindingID
				'BackupFileName' = $LastFullBackup.Group
				'BackupStartDate' = [DateTimeOffset]::New($FullBackupHeader.BackupStartDate, $TimeSpan)
				'BackupFinishDate' = [DateTimeOffset]::New($FullBackupHeader.BackupFinishDate, $TimeSpan)
				'BackupPosition' = $FullBackupHeader.Position
				'BackupType' = $FullBackupHeader.BackupTypeDescription
				'RecoveryModel' = $FullBackupHeader.RecoveryModel
				'FirstLSN' = $FullBackupHeader.FirstLSN
				'LastLSN' = $FullBackupHeader.LastLSN
				'CheckpointLSN' = $FullBackupHeader.CheckpointLSN
				'DatabaseBackupLSN' = $FullBackupHeader.DatabaseBackupLSN
				'RestoreOptions' = $RestoreOptions
			}))

			$LastBackupHeader = $FullBackupHeader

			Write-Verbose "Filename: $(@($LastFullBackup.Group.Name)[0])"
			#EndRegion

			#Region Build Diff Backup Restore
			$CurrentStep++
			$ProgressParameters.Status = [string]::Format('Step {0} of {1}', $CurrentStep, $TotalSteps)
			$ProgressParameters.CurrentOperation = 'Getting Differential backup files'
			$ProgressParameters.PercentComplete = ($CurrentStep - 1) / $TotalSteps * 100

			Write-Verbose $ProgressParameters.CurrentOperation
			Write-Progress @ProgressParameters

			if ($PSCmdlet.ParameterSetName -In $BackupFileInfoParameterSets) {
				$DiffBackups = $BackupFileInfo.where({$_.Extension -eq '.dif'}) | Sort-Object -Property $SortPropertyArray
			} else {
				$SqlBackupFileParameters.BackupType = 'diff'

				$DiffBackups = Get-SqlBackupFile @SqlBackupFileParameters

				if ($null -eq $LastBackupHeader.TimeZone) {
					$TimeSpan = $TimeZoneInfo.GetUtcOffset($LastBackupHeader.BackupFinishDate)
				} else {
					$TimeSpan = [System.TimeSpan]::New(0, $LastBackupHeader.TimeZone, 0)
				}

				$DiffBackups = $DiffBackups.where({$_.BackupDate -gt $([DateTimeOffset]::New($LastBackupHeader.BackupFinishDate, $TimeSpan)).UtcDateTime -and $_.BackupDate -lt $RecoveryDateTime.UtcDateTime}) | Sort-Object -Property $SortPropertyArray
			}

			$DiffBackupGroups = $DiffBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

			foreach ($DiffBackup in $DiffBackupGroups) {
				try {
					$DiffBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($DiffBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
				}
				catch {
					Write-Verbose "Unable to read backup header.  Skipping file $(@($DiffBackup.Group.Name)[0])."

					continue
				}

				if ($DiffBackupHeader.BackupName -eq '*** INCOMPLETE ***' -and $null -eq $DiffBackupHeader.BackupTypeDescription) {
					Write-Verbose "Incomplete backup found in $(@($DiffBackup.Group.Name)[0]) at position $($DiffBackupHeader.Position)"

					continue
				}

				if ($($DiffBackupHeader | Measure-Object).Count -gt 1) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Multiple backups in backup file is not supported'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidOperation,
						@($DiffBackup.Group.FullName)[0]
					)
				}

				if (-not $SkipLogChainCheck -and $DiffBackupHeader.DatabaseBackupLSN -ne $LastBackupHeader.DatabaseBackupLSN) {
					Write-Warning "Diff Backup Name: $(@($DiffBackup.Group.Name)[0])"
					Write-Warning 'Differential backup chain broken'
					Write-Warning "Full Database Backup LSN: $($LastBackupHeader.DatabaseBackupLSN)"
					Write-Warning "Diff Database Backup LSN: $($DiffBackupHeader.DatabaseBackupLSN)"
				} else {
					$LastBackupHeader = $DiffBackupHeader

					$RestoreOptions = [System.Collections.Generic.List[string]]@(
						[string]::Format('FILE = {0}', $DiffBackupHeader.Position),
						[string]::Format('STATS = {0}', $Stats),
						'NORECOVERY'
					)

					if ($null -eq $LastBackupHeader.TimeZone) {
						$TimeSpan = $TimeZoneInfo.GetUtcOffset($LastBackupHeader.BackupStartDate)
					} else {
						$TimeSpan = [System.TimeSpan]::New(0, $LastBackupHeader.TimeZone, 0)
					}

					$RestoreList.Add($([PsCustomObject]@{
						'DatabaseName' = $NewDatabaseName
						'BackupDatabaseName' = $LastBackupHeader.DatabaseName
						'DatabaseGUID' = $LastBackupHeader.BindingID
						'BackupFileName' = $DiffBackup.Group
						'BackupStartDate' = [DateTimeOffset]::New($LastBackupHeader.BackupStartDate, $TimeSpan)
						'BackupFinishDate' = [DateTimeOffset]::New($LastBackupHeader.BackupFinishDate, $TimeSpan)
						'BackupPosition' = $LastBackupHeader.Position
						'BackupType' = $LastBackupHeader.BackupTypeDescription
						'RecoveryModel' = $LastBackupHeader.RecoveryModel
						'FirstLSN' = $LastBackupHeader.FirstLSN
						'LastLSN' = $LastBackupHeader.LastLSN
						'CheckpointLSN' = $LastBackupHeader.CheckpointLSN
						'DatabaseBackupLSN' = $LastBackupHeader.DatabaseBackupLSN
						'RestoreOptions' = $RestoreOptions
					}))

					Write-Verbose "Filename: $(@($DiffBackup.Group.Name)[0])"

					break
				}
			}
			#EndRegion

			#Region Build Log Backup Restore
			if ($FullBackupHeader.RecoveryModel -ne 'SIMPLE' -and -not $LastDatabaseBackup) {
				$CurrentStep++
				$ProgressParameters.Status = [string]::Format('Step {0} of {1}', $CurrentStep, $TotalSteps)
				$ProgressParameters.CurrentOperation = 'Getting transaction log backup files'
				$ProgressParameters.PercentComplete = ($CurrentStep - 1) / $TotalSteps * 100

				Write-Verbose $ProgressParameters.CurrentOperation
				Write-Progress @ProgressParameters

				if ($PSBoundParameters.ContainsKey('Exclude')) {
					$SqlBackupFileParameters.Remove('Exclude')
				}

				if ($PSCmdlet.ParameterSetName -In $BackupFileInfoParameterSets) {
					[SqlServerMaintenance.BackupFileInfo[]]$TrnBackups = $BackupFileInfo.where({$_.Extension -eq '.trn'}) | Sort-Object -Property Name
				} else {
					$SqlBackupFileParameters.BackupType = 'log'

					$TrnBackups = Get-SqlBackupFile @SqlBackupFileParameters

					if ($null -eq $LastBackupHeader.TimeZone) {
						$TimeSpan = $TimeZoneInfo.GetUtcOffset($LastBackupHeader.BackupStartDate)
					} else {
						$TimeSpan = [System.TimeSpan]::New(0, $LastBackupHeader.TimeZone, 0)
					}

					[SqlServerMaintenance.BackupFileInfo[]]$TrnBackups = $TrnBackups.where({$_.BackupDate -ge $([DateTimeOffset]::New($LastBackupHeader.BackupStartDate, $TimeSpan)).UtcDateTime}) | Sort-Object -Property Name
				}

				$TotalSubSteps = [Math]::Ceiling($(New-TimeSpan -Start $LastBackupHeader.BackupStartDate -End $RecoveryDateTime.UtcDateTime).TotalMinutes / 15)
				$CurrentSubStep = 0

				$ProgressParameters1 = @{
					'Id' = 1
					'ParentID' = 0
					'Activity' = 'Evaluate transaction log backups'
					'Status' = [string]::Format('Step {0} of {1}', $CurrentSubStep, $TotalSubSteps)
					'CurrentOperation' = ''
					'PercentComplete' = ($CurrentSubStep - 1) / $TotalSubSteps * 100
				}

				:ParentLoop foreach ($TrnBackup in $TrnBackups) {
					$ProgressParameters1.Activity = 'Evaluating transaction log backups'
					$ProgressParameters1.Status = [string]::Format('File {0} of {1}', $TrnBackups.IndexOf($TrnBackup) + 1, $TrnBackups.Count)
					$ProgressParameters1.CurrentOperation = [string]::Format('Filename: {0}', $TrnBackup.Name)
					$ProgressParameters1.PercentComplete = $TrnBackups.IndexOf($TrnBackup) / $TrnBackups.Count * 100

					Write-Verbose $ProgressParameters1.CurrentOperation
					Write-Progress @ProgressParameters1

					try {
						$TrnBackupHeaders = Get-SmoBackupHeader -DatabaseBackupPath $TrnBackup.FullName -SmoServerObject $SmoServerObject | Sort-Object -Property Position
					}
					catch {
						Write-Verbose "Unable to read backup header.  Skipping file $($TrnBackup.Name)."

						continue
					}

					foreach ($TrnBackupHeader in $TrnBackupHeaders) {
						if ($TrnBackupHeader.BackupName -eq '*** INCOMPLETE ***' -and $null -eq $TrnBackupHeader.BackupTypeDescription) {
							Write-Verbose "Incomplete backup found in $($TrnBackup.Name) at position $($TrnBackupHeader.Position)"

							continue
						}

						if ($null -eq $TrnBackupHeader.TimeZone) {
							$TimeSpan = $TimeZoneInfo.GetUtcOffset($TrnBackupHeader.BackupFinishDate)
						} else {
							$TimeSpan = [System.TimeSpan]::New(0, $TrnBackupHeader.TimeZone, 0)
						}

						$BackupFinishDate = [DateTimeOffset]::New($TrnBackupHeader.BackupFinishDate, $TimeSpan)

						$RestoreOptions = [System.Collections.Generic.List[string]]@(
							[string]::Format('FILE = {0}', $TrnBackupHeader.Position),
							[string]::Format('STATS = {0}', $Stats)
						)

						switch ($LastBackupHeader.BackupTypeDescription) {
							{$_ -in @('Database', 'File or Filegroup')} {
								if (-not $SkipLogChainCheck) {
									if ($TrnBackupHeader.FirstLSN -gt $LastBackupHeader.CheckpointLSN) {
										throw [System.Management.Automation.ErrorRecord]::new(
											[Exception]::New([string]::Format('Transaction log chain broken between database backup {0} and transaction log backup {1}.', $LastFullBackup.Name, $TrnBackup.Name)),
											'1',
											[System.Management.Automation.ErrorCategory]::InvalidResult,
											$TrnBackup.Name
										)
									}
								}

								if ($TrnBackupHeader.LastLSN -lt $LastBackupHeader.LastLSN) {
									Write-Warning -Message ([string]::Format('Transaction log too early.  Skipping file {0}.', $TrnBackup.FullName))

									$LastBackupHeader = $TrnBackupHeader

									continue ParentLoop
								}
							}
							'Transaction Log' {
								if (-not $SkipLogChainCheck) {
									if ($LastBackupHeader.LastLSN -ne $TrnBackupHeader.FirstLSN) {
										throw [System.Management.Automation.ErrorRecord]::new(
											[Exception]::New([string]::Format('Transaction log chain broken at transaction log backup {0}.', $TrnBackup.Name)),
											'1',
											[System.Management.Automation.ErrorCategory]::InvalidResult,
											$TrnBackup.Name
										)
									}
								}

								if ($RestoreList.where({$_.BackupType -eq 'Transaction Log'}).Count -eq 0) {
									if ($RestoreList.where({$_.BackupType -eq 'Database Differential'}).Count -eq 0) {
										$ReferenceHeader = $RestoreList.where({$_.BackupType -in @('Database', 'File or Filegroup')})
									} else {
										$ReferenceHeader = $RestoreList.where({$_.BackupType -in @('Database Differential', 'File Differential')})
									}

									if ($TrnBackupHeader.LastLSN -lt $ReferenceHeader.LastLSN) {
										Write-Warning -Message ([string]::Format('Transaction log too early.  Skipping file {0}.', $TrnBackup.FullName))

										$LastBackupHeader = $TrnBackupHeader

										continue ParentLoop
									}
								}
							}
							{$_ -in @('Database Differential', 'File Differential')} {
								if (-not $SkipLogChainCheck) {
									if ($TrnBackupHeader.FirstLSN -gt $LastBackupHeader.CheckpointLSN) {
										throw [System.Management.Automation.ErrorRecord]::new(
											[Exception]::New([string]::Format('Transaction log chain broken between differential backup {0} and transaction log backup {1}.', $DiffBackup.Name, $TrnBackup.Name)),
											'1',
											[System.Management.Automation.ErrorCategory]::InvalidResult,
											$TrnBackup.Name
										)
									}
								}

								if ($TrnBackupHeader.LastLSN -lt $LastBackupHeader.LastLSN) {
									Write-Warning -Message ([string]::Format('Transaction log too early.  Skipping file {0}.', $TrnBackup.FullName))

									$LastBackupHeader = $TrnBackupHeader

									continue ParentLoop
								}
							}
							Default {
								throw [System.Management.Automation.ErrorRecord]::New(
									[Exception]::New('Unsupported backup type.'),
									'1',
									[System.Management.Automation.ErrorCategory]::NotImplemented,
									$LastBackupHeader.BackupTypeDescription
								)
							}
						}

						if ($BackupFinishDate -lt $RecoveryDateTime) {
							[void]$RestoreOptions.Add('NORECOVERY')
						} else {
							switch ($PSCmdlet.ParameterSetName) {
								{$_ -in $StopBeforeMarkParameterSets} {
									[void]$RestoreOptions.Add([string]::Format("STOPBEFOREMARK = '{0}' AFTER '{1}'", $StopBeforeMark, $RecoveryDateTime.LocalDatetime.ToString()))
								}
								{$_ -in $StopAtParameterSets} {
									[void]$RestoreOptions.Add([string]::Format("STOPAT = '{0}'", $RecoveryDateTime.LocalDatetime.ToString()))
								}
								{$_ -in $BackupFileInfoParameterSets} {
									# No operation.  This is to prevent the default case from being hit when using the BackupFileInfo parameter sets.
								}
								Default {
									throw [System.Management.Automation.ErrorRecord]::New(
										[Exception]::New('Unhandled parameter set.'),
										'1',
										[System.Management.Automation.ErrorCategory]::InvalidOperation,
										$PSCmdlet.ParameterSetName
									)
								}
							}
						}

						$RestoreList.Add($([PsCustomObject]@{
							'DatabaseName' = $NewDatabaseName
							'BackupDatabaseName' = $LastBackupHeader.DatabaseName
							'DatabaseGUID' = $TrnBackupHeader.BindingID
							'BackupFileName' = $TrnBackup
							'BackupStartDate' = [DateTimeOffset]::New($TrnBackupHeader.BackupStartDate, $TimeSpan)
							'BackupFinishDate' = [DateTimeOffset]::New($TrnBackupHeader.BackupFinishDate, $TimeSpan)
							'BackupPosition' = $TrnBackupHeader.Position
							'BackupType' = $TrnBackupHeader.BackupTypeDescription
							'RecoveryModel' = $TrnBackupHeader.RecoveryModel
							'FirstLSN' = $TrnBackupHeader.FirstLSN
							'LastLSN' = $TrnBackupHeader.LastLSN
							'CheckpointLSN' = $TrnBackupHeader.CheckpointLSN
							'DatabaseBackupLSN' = $TrnBackupHeader.DatabaseBackupLSN
							'RestoreOptions' = $RestoreOptions
						}))

						if ($BackupFinishDate -ge $RecoveryDateTime) {
							break ParentLoop
						}

						$LastBackupHeader = $TrnBackupHeader
					}
				}

				Write-Progress -Id 1 -Activity $ProgressParameters1.Activity -Completed

				if ($null -ne $TrnBackups) {
					if ($BackupFinishDate -lt $RecoveryDateTime) {
						Write-Warning -Message ([string]::Format("No transaction log found containing date '{0}' found.", $RecoveryDateTime.LocalDatetime.ToString()))
					}
				}
			}
			#EndRegion

			if (-not $NoRecovery) {
				[void]$($RestoreList | Select-Object -Last 1).RestoreOptions.Remove('NORECOVERY')
			}

			foreach ($RestoreItem in $RestoreList) {
				$Output = [SqlServerMaintenance.Restore]::New()

				$Output.DatabaseName = $NewDatabaseName
				$Output.BackupDatabaseName = $RestoreItem.BackupDatabaseName
				$Output.DatabaseGUID = $RestoreItem.DatabaseGUID
				$Output.BackupFileName = [System.IO.FileInfo[]]$RestoreItem.BackupFileName.FullName
				$Output.BackupStartDate = $RestoreItem.BackupStartDate
				$Output.BackupFinishDate = $RestoreItem.BackupFinishDate
				$Output.BackupPosition = $RestoreItem.BackupPosition
				$Output.BackupType = $RestoreItem.BackupType
				$Output.RecoveryModel = $RestoreItem.RecoveryModel
				$Output.FirstLSN = $RestoreItem.FirstLSN
				$Output.LastLSN = $RestoreItem.LastLSN
				$Output.CheckpointLSN = $RestoreItem.CheckpointLSN
				$Output.DatabaseBackupLSN = $RestoreItem.DatabaseBackupLSN

				$FullNameList = [System.Collections.Generic.List[string]]::New()

				foreach ($FullName in $RestoreItem.BackupFileName.FullName) {
					$FullNameList.Add([string]::Format("DISK = N'{0}'", $FullName))
				}

				switch ($RestoreItem.BackupType) {
					{$_ -in @('Database', 'Database Differential')} {
						$FormatStringArray = @(
							$NewDatabaseName,
							[string]::Join("`n,`t", $FullNameList),
							[string]::Join("`n,`t", $RestoreItem.RestoreOptions)
						)

						$FormatString = "RESTORE DATABASE [{0}]`nFROM {1}`nWITH {2};"
					}
					{$_ -in @('File or Filegroup', 'File Differential')} {
						$BackupFileList = Get-SmoBackupFileList -SmoServerObject $SmoServerObject -DatabaseBackupPath @($RestoreItem.BackupFileName.FullName)[0]

						$FileGroupList = [System.Collections.Generic.List[string]]::New()

						foreach ($BackupFile in $BackupFileList.where({$_.IsPresent})) {
							if ($BackupFile.Type -eq 'L') {
								continue
							}

							$FileGroup = [string]::Format("FILEGROUP = '{0}'", $BackupFile.FileGroupName)

							if (-not $FileGroupList.Contains($FileGroup)) {
								$FileGroupList.Add($FileGroup)
							}
						}

						$FormatStringArray = @(
							$NewDatabaseName,
							[string]::Join("`n,`t", $FileGroupList),
							[string]::Join("`n,`t", $FullNameList),
							[string]::Join("`n,`t", $RestoreItem.RestoreOptions)
						)

						$FormatString = "RESTORE DATABASE [{0}]`n`t{1}`nFROM {2}`nWITH {3};"
					}
					{$_ -in @('Partial', 'Differential Partial')} {
						$FormatStringArray = @(
							$NewDatabaseName,
							[string]::Join("`n,`t", $FullNameList),
							[string]::Join("`n,`t", $RestoreItem.RestoreOptions)
						)

						$FormatString = "RESTORE DATABASE [{0}]`nREAD_WRITE_FILEGROUPS`nFROM {2}`nWITH {3};"
					}
					'Transaction Log' {
						$FormatStringArray = @(
							$NewDatabaseName,
							[string]::Join("`n,`t", $FullNameList),
							[string]::Join("`n,`t", $RestoreItem.RestoreOptions)
						)

						$FormatString = "RESTORE LOG [{0}]`nFROM {1}`nWITH {2};"
					}
					Default {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Unknown backup type.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidArgument,
							$RestoreItem.BackupType
						)
					}
				}

				$Output.RestoreDML = [string]::Format($FormatString, $FormatStringArray)

				$Output
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -NotIn $SmoParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}

			if (Test-Path -Path Variable:\ProgressParameters1) {
				Write-Progress -Id 1 -Activity $ProgressParameters1.Activity -Completed
			}

			Write-Progress -Id 0 -Activity 'Gathering Backup information' -Completed
		}
	}

	end {
	}
}

function Get-DatabaseTransactionLogInfo {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.DatabaseTransactionLogInfo])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlServerInstanceParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SqlConnection = Connect-SqlServerInstance @SqlServerInstanceParameters
			}
		}
		catch {
			throw $_
		}
	}

	process {
		foreach ($Database in $DatabaseName) {
			try {
				$VLFDataTable = Get-DatabaseTransactionLogInfoDataSet -SqlConnection $SqlConnection -DatabaseName $Database

				foreach ($Row in $VLFDataTable.Rows) {
					$Output = [SqlServerMaintenance.DatabaseTransactionLogInfo]::New()

					$Output.DatabaseName = $Database

					foreach ($ColumnName in $VLFDataTable.Columns.ColumnName) {
						if ($Row.$ColumnName -isnot [System.DBNull]) {
							$Output.$ColumnName = $Row.$ColumnName
						}
					}

					$Output
				}
			}
			catch {
				throw $_
			}
			finally {
				if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}
		}
	}

	end {
	}
}

function Get-LSPrimaryDatabase {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlLogShippingPrimary])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName
	)

	begin {
		$Query_LogShipping = "SELECT PrimaryID = pd.primary_id
			,	PrimaryDatabase = pd.primary_database
			,	BackupDirectory = pd.backup_directory
			,	BackupShare = pd.backup_share
			,	BackupRetentionPeriod_Minutes = pd.backup_retention_period
			,	MonitorServer = pd.monitor_server
			,	ServerSecurityMode = CASE pd.monitor_server_security_mode
					WHEN 0 THEN 'SQL Server Authentication'
					WHEN 1 THEN 'Windows Authentication' END
			,	BackupCompression = CASE pd.backup_compression
					WHEN 0 THEN 'Disabled'
					WHEN 1 THEN 'Enabled'
					WHEN 2 THEN 'Server Default' END
			,	PrimaryServer = mp.primary_server
			,	BackupThreshold_Minutes = mp.backup_threshold
			,	ThresholdAlertEnabled = mp.threshold_alert_enabled
			,	LastBackupFile = mp.last_backup_file
			,	LastBackupDate = mp.last_backup_date
			,	HistoryRetentionPeriod_Minutes = mp.history_retention_period
			,	SecondaryServer = ps.secondary_server
			,	SecondaryDatabase = ps.secondary_database
			FROM msdb.dbo.log_shipping_primary_databases pd
			INNER JOIN msdb.dbo.log_shipping_monitor_primary mp ON pd.primary_id = mp.primary_id
			INNER JOIN msdb.dbo.log_shipping_primary_secondaries ps ON pd.primary_id = ps.primary_id
			{0}
			ORDER BY PrimaryDatabase;"

		if ($PSBoundParameters.ContainsKey('DatabaseName')) {
			$Query_LogShipping = [string]::Format($Query_LogShipping, "WHERE pd.primary_database = N'$DatabaseName'")
		} else {
			$Query_LogShipping = [string]::Format($Query_LogShipping, '')
		}
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlCommandText' = $Query_LogShipping
				'OutputAs' = 'DataTable'
			}

			if ($PSCmdlet.ParameterSetName -eq 'ServerInstance') {
				$SqlClientDataSetParameters.Add('ServerInstance', $ServerInstance)
				$SqlClientDataSetParameters.Add('DatabaseName', 'msdb')
			} else {
				$SqlConnection.ChangeDatabase('msdb')

				$SqlClientDataSetParameters.Add('SqlConnection', $SqlConnection)
			}

			$DataTable = Get-SqlClientDataSet @SqlClientDataSetParameters


			foreach ($Row in $DataTable[0]) {
				$Output = [SqlServerMaintenance.SqlLogShippingPrimary]::New()

				foreach ($ColumnName in $DataTable.Columns.ColumnName) {
					if ($Row.$ColumnName -isnot [System.DBNull]) {
						$Output.$ColumnName = $Row.$ColumnName
					}
				}

				$Output
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-LSSecondaryDatabase {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlLogShippingSecondary])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName
	)

	begin {
		$Query_LogShipping = "SELECT SecondaryID = s.secondary_id
			,	PrimaryServer = s.primary_server
			,	PrimaryDatabase = s.primary_database
			,	BackupSourceDirectory = s.backup_source_directory
			,	BackupDestinationDirectory = s.backup_destination_directory
			,	FileRetentionPeriod_Minutes = s.file_retention_period
			,	MonitorServer = s.monitor_server
			,	MonitorServerSecurityMode = CASE s.monitor_server_security_mode
					WHEN 0 THEN 'SQL Server Authentication'
					WHEN 1 THEN 'Windows Authentication' END
			,	LastCopiedFile = s.last_copied_file
			,	LastCopiedDate = s.last_copied_date
			,	SecondaryDatabase = sd.secondary_database
			,	RestoreDelay_Minutes = sd.restore_delay
			,	RestoreAll = sd.restore_all
			,	RestoreMode = CASE sd.restore_mode
					WHEN 0 THEN 'NORECOVERY'
					WHEN 1 THEN 'STANDBY' END
			,	DisconnectUsers = sd.disconnect_users
			,	BlockSize = sd.block_size
			,	BufferCount = sd.buffer_count
			,	MaxTransferSize = sd.max_transfer_size
			,	LastRestoredFile = sd.last_restored_file
			,	LastRestoredDate = sd.last_restored_date
			FROM msdb.dbo.log_shipping_secondary s
			INNER JOIN msdb.dbo.log_shipping_secondary_databases sd ON s.secondary_id = sd.secondary_id
			{0}
			ORDER BY PrimaryDatabase;"

		if ($PSBoundParameters.ContainsKey('DatabaseName')) {
			$Query_LogShipping = [string]::Format($Query_LogShipping, "WHERE s.primary_database = N'$DatabaseName'")
		} else {
			$Query_LogShipping = [string]::Format($Query_LogShipping, '')
		}
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlCommandText' = $Query_LogShipping
				'OutputAs' = 'DataTable'
			}

			if ($PSCmdlet.ParameterSetName -eq 'ServerInstance') {
				$SqlClientDataSetParameters.Add('ServerInstance', $ServerInstance)
				$SqlClientDataSetParameters.Add('DatabaseName', 'msdb')
			} else {
				$SqlConnection.ChangeDatabase('msdb')

				$SqlClientDataSetParameters.Add('SqlConnection', $SqlConnection)
			}

			$DataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			foreach ($Row in $DataTable[0]) {
				$Output = [SqlServerMaintenance.SqlLogShippingSecondary]::New()

				foreach ($ColumnName in $DataTable.Columns.ColumnName) {
					if ($Row.$ColumnName -isnot [System.DBNull]) {
						$Output.$ColumnName = $Row.$ColumnName
					}
				}

				$Output
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Get-SqlDatabaseSnapshot {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.DatabaseSnapshot])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseSnapshotName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('Database-ServerInstance', 'Snapshot-ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($PSBoundParameters.ContainsKey('DatabaseSnapshotName')) {
					[scriptblock]$FilterBlock = {$_.Name -eq $DatabaseSnapshotName -and $_.DatabaseSnapshotBaseName -eq $DatabaseName -and $_.IsDatabaseSnapshot -eq $true}
				} else {
					[scriptblock]$FilterBlock = {$_.DatabaseSnapshotBaseName -eq $DatabaseName -and $_.IsDatabaseSnapshot -eq $true}
				}
			} elseif ($PSBoundParameters.ContainsKey('DatabaseSnapshotName')) {
				[scriptblock]$FilterBlock = {$_.Name -eq $DatabaseSnapshotName -and $_.IsDatabaseSnapshot -eq $true}
			} else {
				[scriptblock]$FilterBlock = {$_.IsDatabaseSnapshot -eq $true}
			}

			$Databases = $SmoServerObject.Databases.Where($FilterBlock)

			foreach ($Database in $Databases) {
				[SqlServerMaintenance.DatabaseSnapshot]::New($Database)
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlInstanceDataFileUsage {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlDataFileUsage])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$FreeSpaceThreshold = 15,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$MinimumSamples = 5,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$StatisticPeriod = 30,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$ProjectionPeriod = 30,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$MinimumFileGrowth = 64,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateInterval(0, 1, $false, $false)]
		[decimal]$ReliabilityThreshold = 0.85
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($Script:OutputMethod -ne 'ConsoleHost') {
				$EmailTemplate = $Script:PSMConfig.Config.EMailTemplates.SelectSingleNode('./EmailTemplate[@Name="Message"]')
				$MailMessageTemplate = Join-Path -Path $Script:TemplatePath -ChildPath $EmailTemplate.TemplateName -Resolve

				if ($PSVersionTable.PSEdition -eq 'Core') {
					if ($PSVersionTable.Platform -eq 'Win32NT') {
						[void][Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms.DataVisualization')
					} else {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Non-interactive session is not supported on this platform.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidOperation,
							$PSVersionTable.Platform
						)
					}
				} else {
					[void][Reflection.Assembly]::LoadWithPartialName('System.Windows.Forms.DataVisualization')
				}
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.Database.TableName
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Data File Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryString = "SELECT CollectionDate
		,	CAST(SWITCHOFFSET(CollectionDate, '+00:00') AS DateTime) AS CollectionDateUTC
		,	[FileSizeMB]
		,	[UsedSpaceMB]
		FROM [{0}].[{1}]
		WHERE DatabaseName = N'{2}'
			AND LogicalFileName = N'{3}'
		ORDER BY CollectionDateUTC;"

		$DataFileProperties = @(
			'DatabaseName',
			'DataFileName',
			'DataFileSize',
			'DataFileAvailablePercent',
			'RecommendedDataFileSize',
			'Reliability',
			'RecommendedAutoGrowth'
		)
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to evaluate data file usage on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				foreach ($FileGroup in $Database.FileGroups.where({$_.FileGroupType -ne 'MemoryOptimizedDataFileGroup'})) {
					foreach ($File in $FileGroup.Files) {
						try {
							$File.Refresh()

							$SqlDataFileUsage = [SqlServerMaintenance.SqlDataFileUsage]::New()

							$SqlDataFileUsage.SqlInstance = $SmoServerObject.Name
							$SqlDataFileUsage.DatabaseName = $Database.Name
							$SqlDataFileUsage.FileGroupName = $FileGroup.Name
							$SqlDataFileUsage.DataFileName = $File.Name
							$SqlDataFileUsage.DataFileSize = $File.Size / 1024
							$SqlDataFileUsage.DataFileUsedSpace = $File.UsedSpace / 1024
							$SqlDataFileUsage.DataFileAvailableSpace = $File.AvailableSpace / 1024

							$FormatStringArray = @(
								$StatisticsSchemaName,
								$StatisticsTableName,
								$SqlDataFileUsage.DatabaseName,
								$SqlDataFileUsage.DataFileName
							)

							$StatsQuery = [string]::Format($QueryString, $FormatStringArray)

							$DataSet = $SmoServerObject.Databases[$StatisticsDatabaseName].ExecuteWithResults($StatsQuery)

							$SampleCount = $DataSet.Tables[0].Rows.Count

							if ($SampleCount -ge $MinimumSamples) {
								$DataView = [System.Data.DataView]::New($DataSet.Tables[0])

								if ($SampleCount -gt $StatisticPeriod) {
									$DayStart = $DataSet.Tables[0].Rows[$SampleCount - $StatisticPeriod].CollectionDateUTC.DateTime

									$DataView.RowFilter = [string]::Format('CollectionDateUTC >= #{0}#', $DayStart.ToString())
								}

								$LinearRegression = [Regression.Linear]::New($DataView.CollectionDate.DateTime.ToOADate(), $DataView.UsedSpaceMB)

								$MeasuredStat = [PsCustomObject][Ordered]@{
									'FirstDateTime' = ($DataView.CollectionDate | Measure-Object -Minimum).Minimum
									'LastDateTime' = ($DataView.CollectionDate | Measure-Object -Maximum).Maximum
									'MaxFileSizeMB' = ($DataView.FileSizeMB | Measure-Object -Maximum).Maximum
									'MinUsedSpaceMB' = ($DataView.UsedSpaceMB | Measure-Object -Minimum).Minimum
								}

								if ([System.Double]::IsNaN($LinearRegression.Slope)) {
									$RecommendedAutoGrowth = $MinimumFileGrowth
									[int]$RecommendedDataFileSize = $SqlDataFileUsage.DataFileSize + $MinimumFileGrowth
								} else {
									[int]$RecommendedAutoGrowth = $LinearRegression.Slope * $ProjectionPeriod

									if ($RecommendedAutoGrowth -lt $MinimumFileGrowth) {
										$RecommendedAutoGrowth = $MinimumFileGrowth
									}

									[int]$RecommendedDataFileSize = $LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.ToOADate() + $ProjectionPeriod) * (100 / (100 - $FreeSpaceThreshold))

									if ($RecommendedDataFileSize - $SqlDataFileUsage.DataFileSize -lt $MinimumFileGrowth) {
										[int]$RecommendedDataFileSize = $SqlDataFileUsage.DataFileSize + $MinimumFileGrowth
									}
								}

								if ($SqlDataFileUsage.DataFileSize -lt $MinimumFileGrowth) {
									if ($SqlDataFileUsage.DataFileUsedSpace -lt $($MinimumFileGrowth * (1 - ($FreeSpaceThreshold / 100)))) {
										$RecommendedDataFileSize = $MinimumFileGrowth
									}
								}

								if ($SqlDataFileUsage.DataFileUsedSpace * (100 / (100 - $FreeSpaceThreshold)) + $MinimumFileGrowth -gt $RecommendedDataFileSize) {
									$RecommendedDataFileSize = $SqlDataFileUsage.DataFileUsedSpace * (100 / (100 - $FreeSpaceThreshold)) + $MinimumFileGrowth
								}

								if ($SqlDataFileUsage.DataFileAvailablePercent -lt $FreeSpaceThreshold) {
									$SqlDataFileUsage.RecommendedDataFileSize = $RecommendedDataFileSize
								} else {
									$SqlDataFileUsage.RecommendedDataFileSize = $SqlDataFileUsage.DataFileSize
								}

								$SqlDataFileUsage.Reliability = [math]::Round($LinearRegression.rSquared, 4, [MidpointRounding]::AwayFromZero)

								if ($SampleCount -ge $StatisticPeriod) {
									$SqlDataFileUsage.RecommendedAutoGrowth = $RecommendedAutoGrowth
								}

								$SqlDataFileUsage.DailyGrowthRate = $LinearRegression.Slope

								$FileGroupObject = $SmoServerObject.Databases[$SqlDataFileUsage.DatabaseName].FileGroups[$SqlDataFileUsage.FileGroupName]

								if ($SqlDataFileUsage.DataFileAvailablePercent -lt $FreeSpaceThreshold -and $LinearRegression.rSquared -gt $ReliabilityThreshold -and $FileGroupObject.Files.Count -eq 1) {
									$DataFileObject = $FileGroupObject.Files[0]

									$DataFileObject.Size = $SqlDataFileUsage.RecommendedDataFileSize * 1024

									$DataFileObject.Alter()
									$DataFileObject.Refresh()

									$SqlDataFileUsage.DataFileSize = $SqlDataFileUsage.RecommendedDataFileSize
									$SqlDataFileUsage.DataFileAvailableSpace = $DataFileObject.AvailableSpace / 1024
								}
							} else {
								if ($SqlDataFileUsage.DataFileAvailablePercent -lt $FreeSpaceThreshold) {
									$SqlDataFileUsage.RecommendedDataFileSize = $SqlDataFileUsage.DataFileUsedSpace * (100 / (100 - $FreeSpaceThreshold)) + $MinimumFileGrowth
								} else {
									$SqlDataFileUsage.RecommendedDataFileSize = $SqlDataFileUsage.DataFileSize
								}
							}

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$SqlDataFileUsage
								}
								Default {
									if ($SqlDataFileUsage.DataFileAvailablePercent -lt $FreeSpaceThreshold) {
										if ($SampleCount -lt $MinimumSamples -or $LinearRegression.rSquared -le $ReliabilityThreshold -or $FileGroupObject.Files.Count -gt 1) {
											#Region Create Chart
											if ($SampleCount -ge $MinimumSamples) {
												if ($LinearRegression.Slope -lt 1) {
													$FormatStringArray = @(
														[math]::Round($LinearRegression.Slope * 1024, 2, [MidpointRounding]::AwayFromZero),
														'KB'
													)
												} else {
													$FormatStringArray = @(
														[math]::Round($LinearRegression.Slope, 2, [MidpointRounding]::AwayFromZero),
														'MB'
													)
												}

												$DailyGrowRateText = [string]::Format('Daily Growth Rate: {0} {1}', $FormatStringArray)

												if ([System.Double]::IsNaN($LinearRegression.Slope) -or [math]::Round($LinearRegression.Slope, 10, [MidpointRounding]::AwayFromZero) -eq 0) {
													$DaysLeft = [math]::Round($($DataView.Count / 2), 0, [MidpointRounding]::AwayFromZero)
												} else {
													$DaysLeft = [int]((($SqlDataFileUsage.DataFileSize - $LinearRegression.YIntercept) / $LinearRegression.Slope) - $MeasuredStat.LastDateTime.DateTime.ToOADate())
												}

												if ($DaysLeft -le 0 -or $DaysLeft -gt $($DataView.Count / 2)) {
													$DaysLeft = [math]::Round($($DataView.Count / 2), 0, [MidpointRounding]::AwayFromZero)
												}

												$Offset_X = ($MeasuredStat.LastDateTime - $MeasuredStat.FirstDateTime).TotalDays / 20
												$Offset_Y = ($MeasuredStat.MaxFileSizeMB - $MeasuredStat.MinUsedSpaceMB) / 8

												$AxisMinimum_X = [System.Math]::Floor($MeasuredStat.FirstDateTime.AddDays(-$Offset_X).DateTime.ToOADate())
												$AxisMaximum_X = [System.Math]::Ceiling($MeasuredStat.LastDateTime.AddDays($Offset_X + $DaysLeft).DateTime.ToOADate())

												$AxisMinimum_Y = [System.Math]::Floor($MeasuredStat.MinUsedSpaceMB - $Offset_Y)

												if ([System.Math]::Ceiling($MeasuredStat.MaxFileSizeMB) -gt $LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.AddDays($DaysLeft).ToOADate())) {
													$AxisMaximum_Y = [System.Math]::Ceiling($MeasuredStat.MaxFileSizeMB + $Offset_Y)
												} else {
													$AxisMaximum_Y = [System.Math]::Ceiling($LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.AddDays($DaysLeft).ToOADate()) + $Offset_Y)
												}

												#Region PlotModel
												$PlotModel = [ScottPlot.Plot]::New()

												$PlotModel.FigureBackground.Color = [ScottPlot.Colors]::Transparent
												$PlotModel.Layout.Fixed([ScottPlot.PixelPadding]::New(128, 32, 160, 96))

												#Region Title
												$TitleAxis = $PlotModel.Axes.AddTopAxis()
												$TitleAxis.Label.Text = "Logical File Growth`n"
												$TitleAxis.Label.ForeColor = [ScottPlot.Color]::FromHex('#1E90FF')
												$TitleAxis.Label.FontName = 'Arial'
												$TitleAxis.Label.FontSize = 24
												$TitleAxis.Label.Bold = $true
												$TitleAxis.FrameLineStyle.Width = 0
												#EndRegion

												#Region Subtitle
												$SubTitleAxis = $PlotModel.Axes.AddTopAxis()
												$SubTitleAxis.Label.Text = $DailyGrowRateText
												$SubTitleAxis.Label.FontName = 'Arial'
												$SubTitleAxis.Label.FontSize = 16
												$SubTitleAxis.Label.Bold = $false
												$SubTitleAxis.Label.ForeColor = [ScottPlot.Color]::FromHex('#1E90FF')
												$SubTitleAxis.Label.Alignment = [ScottPlot.Alignment]::LowerCenter
												$SubTitleAxis.FrameLineStyle.Width = 0
												$SubTitleAxis.PaddingOutsideAxisLabels = 8
												#EndRegion

												#Region Legend
												$Legend = $PlotModel.ShowLegend([ScottPlot.Edge]::Bottom)
												$Legend.Legend.BackgroundColor = [ScottPlot.Colors]::Transparent
												$Legend.Legend.FontSize = 16
												$Legend.Legend.FontName = 'Arial'
												$Legend.Legend.FontColor = [ScottPlot.Color]::FromHex('#1E90FF')
												$Legend.Legend.Orientation = [ScottPlot.Orientation]::Horizontal
												$Legend.Legend.InterItemPadding = 32
												# $Legend.Legend.Padding = [ScottPlot.PixelPadding]::New(0, 0, 0, 16)
												#EndRegion

												#Region X Axes
												$PlotModel.Grid.XAxisStyle.IsVisible = $true
												$PlotModel.Grid.XAxisStyle.MajorLineStyle.Color = [ScottPlot.Colors]::Gray
												$PlotModel.Grid.XAxisStyle.FillColor1 = [ScottPlot.Colors]::Gray.WithOpacity(0.05)
												$PlotModel.Grid.XAxisStyle.FillColor2 = [ScottPlot.Colors]::Gray.WithOpacity(0.07)
												$PlotModel.Grid.XAxisStyle.MinorLineStyle.Color = [ScottPlot.Colors]::LightGray
												$PlotModel.Grid.XAxisStyle.MinorLineStyle.Width = 0

												$ManualTicks = [ScottPlot.TickGenerators.NumericManual]::new()

												$Interval = [System.Math]::Floor((($AxisMaximum_X - $AxisMinimum_X) + $DaysLeft) / 12)

												for ($DayOffset = 0; $DayOffset -lt [System.Math]::Ceiling($AxisMaximum_X - $AxisMinimum_X); $DayOffset++) {
													$CurrentDate = $AxisMinimum_X + $DayOffset

													if ($DayOffset % $Interval -eq 0) {
														$ManualTicks.AddMajor($CurrentDate, [datetime]::FromOADate($CurrentDate).ToString('yyyy-MM-dd'))
													} else {
														$ManualTicks.AddMinor($CurrentDate)
													}
												}

												$PlotModel.Axes.Bottom.TickGenerator = $ManualTicks
												$PlotModel.Axes.Bottom.TickLabelStyle.Rotation = -45
												$PlotModel.Axes.Bottom.TickLabelStyle.Alignment = [ScottPlot.Alignment]::MiddleRight
												$PlotModel.Axes.Bottom.MinimumSize = 96
												$PlotModel.Axes.Bottom.LabelAlignment = [ScottPlot.Alignment]::LowerLeft
												$PlotModel.Axes.Bottom.Label.ForeColor = [ScottPlot.Color]::FromHex('#1E90FF')
												$PlotModel.Axes.Bottom.TickLabelStyle.OffsetY = 10
												$PlotModel.Axes.Bottom.TickLabelStyle.FontSize = 16
												#EndRegion

												#Region Y Axes
												$PlotModel.Grid.YAxisStyle.IsVisible = $true
												$PlotModel.Grid.YAxisStyle.MajorLineStyle.Color = [ScottPlot.Colors]::Gray
												$PlotModel.Grid.YAxisStyle.FillColor1 = [ScottPlot.Colors]::Gray.WithOpacity(0.05)
												$PlotModel.Grid.YAxisStyle.FillColor2 = [ScottPlot.Colors]::Gray.WithOpacity(0.07)

												$PlotModel.Axes.Left.Label.Text = "Used Space (MB)"
												$PlotModel.Axes.Left.Label.ForeColor = [ScottPlot.Color]::FromHex('#1E90FF')
												$PlotModel.Axes.Left.Label.FontName = 'Arial'
												$PlotModel.Axes.Left.Label.FontSize = 16
												$PlotModel.Axes.Left.Label.Bold = $true
												$PlotModel.Axes.Left.MinimumSize = 80
												$PlotModel.Axes.Left.TickLabelStyle.FontSize = 16
												#EndRegion

												$PlotModel.Axes.SetLimitsX($AxisMinimum_X, $AxisMaximum_X)
												$PlotModel.Axes.SetLimitsY($AxisMinimum_Y, $AxisMaximum_Y)
												$PlotModel.Axes.Color([ScottPlot.Color]::FromHex('#1E90FF'))

												#Region Scatter Plot
												$ScatterPoints = $PlotModel.Add.ScatterPoints($DataView.CollectionDate.DateTime.ToOADate(), $DataView.UsedSpaceMB)
												$ScatterPoints.LegendText = 'Used Space'
												$ScatterPoints.MarkerSize = 12
												$ScatterPoints.MarkerFillColor = [ScottPlot.Color]::FromHex('#FF5722')
												$ScatterPoints.MarkerLineColor = [ScottPlot.Color]::FromHex('#FF5722')
												$ScatterPoints.FillY = $true
												$ScatterPoints.FillYColor = [ScottPlot.Colors]::Violet
												#EndRegion

												#Region Current Size Stair Step
												$StairStepPoints = $PlotModel.Add.ScatterPoints($DataView.CollectionDate.DateTime.ToOADate(), $DataView.FileSizeMB)
												$StairStepPoints.LegendText = 'Logical File Size'
												$StairStepPoints.ConnectStyle = [ScottPlot.ConnectStyle]::StepHorizontal
												$StairStepPoints.Color = [ScottPlot.Color]::FromHex('#00FF85')
												$StairStepPoints.LineStyle.Width = 2
												$StairStepPoints.LineStyle.Pattern = [ScottPlot.LinePattern]::Solid
												#EndRegion

												if (-not [System.Double]::IsNaN($LinearRegression.Slope)) {
													#Region Trend Line
													$Line = $PlotModel.Add.Line($MeasuredStat.FirstDateTime.DateTime.ToOADate(), $LinearRegression.CalculatePrediction($MeasuredStat.FirstDateTime.DateTime.ToOADate()), $MeasuredStat.LastDateTime.DateTime.ToOADate(), $LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.ToOADate()))
													$Line.LegendText = 'Growth Trend'
													$Line.LineWidth = 3
													$Line.LineColor = [ScottPlot.Color]::FromHex('#1E90FF')
													#EndRegion

													#Region Projection
													$Line2 = $PlotModel.Add.Line($MeasuredStat.LastDateTime.DateTime.ToOADate(), $LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.ToOADate()), $MeasuredStat.LastDateTime.DateTime.AddDays($DaysLeft).ToOADate(), $LinearRegression.CalculatePrediction($MeasuredStat.LastDateTime.DateTime.AddDays($DaysLeft).ToOADate()))
													$Line2.LegendText = 'Trend Projection'
													$Line2.LineWidth = 3
													$Line2.LinePattern = [ScottPlot.LinePattern]::Dotted
													$Line2.LineColor = [ScottPlot.Color]::FromHex('#1E90FF')
													#EndRegion
												}

												#[Void]$PlotModel.SavePng($ChartFileName, 1024, 768)
												$ImageBytes = $PlotModel.GetImageBytes(1024, 768, [ScottPlot.ImageFormat]::Png)
												#EndRegion

												$MemoryStream = [System.IO.MemoryStream]::New($ImageBytes)

												$MemoryStream.Position = 0
											}
											#EndRegion

											if ($SampleCount -ge $MinimumSamples) {
												$MailAttachment = Format-MailAttachment -FileName 'graph.png' -FileStream $MemoryStream -Inline
											}

											[xml]$XmlDocument = [System.Xml.XmlDocument]::New()
											$XmlDeclaration = $XmlDocument.CreateXmlDeclaration('1.0', 'UTF-8', $null)
											[void]$XmlDocument.AppendChild($XmlDeclaration)

											$RootElement = $XmlDocument.CreateNode('element', 'DataFile', $null)

											$Properties = $SqlDataFileUsage | Select-Object $DataFileProperties

											foreach ($Property in $Properties.PsObject.Properties) {
												$Element = $XmlDocument.CreateElement($Property.Name)
												$Element.InnerText = $Property.Value
												[void]$RootElement.AppendChild($Element)
											}

											[void]$XmlDocument.AppendChild($RootElement)

											$XsltArgumentList = [System.Xml.Xsl.XsltArgumentList]::New()
											$XsltArgumentList.Clear()
											$XsltArgumentList.AddParam('SqlInstance', $null, $SmoServerObject.Name)
											$XsltArgumentList.AddParam('DatabaseName', $null, $SqlDataFileUsage.DatabaseName)
											$XsltArgumentList.AddParam('EventDate', $null, $([DateTime]::Now).DateTime)

											if ($SampleCount -ge $MinimumSamples) {
												$XsltArgumentList.AddParam('HasGraph', $null, $true)
											} else {
												$XsltArgumentList.AddParam('HasGraph', $null, $false)
											}

											$EmailBody = Format-XslTemplate -XslTemplatePath $MailMessageTemplate -XmlContent $XmlDocument -XsltArgumentList $XsltArgumentList

											$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()
											$MailMessageParameters.Add('Subject', 'Low Available Database Space')
											$MailMessageParameters.Add('Body', $EmailBody)

											if ($SampleCount -ge $MinimumSamples) {
												$MailMessageParameters.Add('MailAttachment', $MailAttachment)
											}

											Send-MailToolMessage @MailMessageParameters
										}
									}
								}
							}
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError($ErrorRecord)
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Data File Usage Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
						finally {
							if (Test-Path -Path Variable:DataView) {
								$DataView.Dispose()
							}
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Data File Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if (Test-Path -Path Variable:MemoryStream) {
				$MemoryStream.Close()
				$MemoryStream.Dispose()
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlInstanceLogFileGrowthRate {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlLogFileGrowth])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateInterval(0, 1, $false, $false)]
		[decimal]$LogAutoGrowthThreshold = 0.125
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Log File Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$LogFileProperties = @(
			'LogFileName',
			'LogFileSize',
			@{l='AutoGrowth'; e={
				if ($_.GrowthType -eq 'KB') {
					$_.AutoGrowth / 1024
				} else {
					$_.AutoGrowth
				}
			}}
			'MinimumRecommendedAutoGrowth',
			'AutoGrowthPercentageOfFileSize'
		)
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to evaluate log file growth rate on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				foreach ($LogFile in $Database.LogFiles) {
					try {
						$SqlLogFileGrowth = [SqlServerMaintenance.SqlLogFileGrowth]::New()

						$SqlLogFileGrowth.DatabaseName = $Database.Name
						$SqlLogFileGrowth.LogFileName = $LogFile.Name
						$SqlLogFileGrowth.LogFileSize = $LogFile.Size / 1024
						$SqlLogFileGrowth.AutoGrowth = $LogFile.Growth
						$SqlLogFileGrowth.GrowthType = $LogFile.GrowthType
						$SqlLogFileGrowth.MinimumRecommendedAutoGrowth = [math]::Round($SqlLogFileGrowth.LogFileSize * $LogAutoGrowthThreshold, 0, [MidpointRounding]::AwayFromZero)

						if ($SqlLogFileGrowth.MinimumRecommendedAutoGrowth -lt 64) {
							$SqlLogFileGrowth.MinimumRecommendedAutoGrowth = 64
						}

						switch ($Script:OutputMethod) {
							'ConsoleHost' {
								$SqlLogFileGrowth
							}
							Default {
								if ($SqlLogFileGrowth.GrowthType -ne 'None' -and $SqlLogFileGrowth.AutoGrowthPercentageOfFileSize -lt $LogAutoGrowthThreshold * 100) {
									$XmlDocument = $SqlLogFileGrowth | Select-Object $LogFileProperties | ConvertTo-Xml -NoTypeInformation

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $SqlLogFileGrowth.DatabaseName
									}

									$EmailBody = Build-MailBody -Xml $XmlDocument -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()
									$MailMessageParameters.Add('Subject', 'Log Auto Growth Set to Low')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}
					catch {
						$ErrorRecord = $_

						switch ($Script:OutputMethod) {
							'ConsoleHost' {
								$PSCmdlet.WriteError($ErrorRecord)
							}
							Default {
								$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

								$SummaryItem = [ordered]@{
									'SqlInstance' = $SmoServerObject.Name
									'DatabaseName' = $LogFile.DatabaseName
									'LogFileName' = $LogFile.Name
								}

								$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

								$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

								$MailMessageParameters.Add('Subject', 'SQL Log File Usage Failure')
								$MailMessageParameters.Add('Body', $EmailBody)

								Send-MailToolMessage @MailMessageParameters
							}
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Log File Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlInstanceLogFileVLFCount {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlLogFileVLFCount])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$VLFCountThreshold = 100
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Transaction Log Non-Optimized Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$Query_VLFCount = "SELECT d.[name] AS DatabaseName
			,	l.total_vlf_count AS TotalVLFCount
			,	l.total_vlf_count - ((ROUND(l.total_log_size_mb, 0) - (CAST(ROUND(l.total_log_size_mb, 0) AS decimal(9, 0)) % 16384)) / 4096) AS AdjustedVLFCount
			,	l.total_log_size_mb AS TotalLogSizeMB
			FROM sys.databases d
			CROSS APPLY sys.dm_db_log_stats(d.database_id) l
			LEFT OUTER JOIN sys.dm_hadr_database_replica_states drs ON d.database_id = drs.database_id
			LEFT OUTER JOIN sys.availability_replicas ar ON drs.replica_id = ar.replica_id
				AND drs.replica_id = ar.replica_id
			LEFT OUTER JOIN sys.dm_hadr_availability_replica_states ars ON drs.replica_id = ars.replica_id
				AND drs.group_id = ars.group_id
			WHERE l.total_vlf_count > {0}
				AND d.state_desc NOT IN ('OFFLINE', 'RESTORING')
				AND d.is_in_standby = 0
				AND d.source_database_id IS NULL
				AND ((drs.is_local = 1 AND ars.[operational_state] = 2 AND ars.[role] = 1)
					OR drs.is_local IS NULL)
			{1};"

		if ($PSBoundParameters.ContainsKey('DatabaseName')) {
			$FormatStringArray = @(
				$VLFCountThreshold,
				[string]::Format("	AND d.[name] = N'{0}'", $DatabaseName)
			)
		} else {
			$FormatStringArray = @(
				$VLFCountThreshold,
				'ORDER BY [name]'
			)
		}

		$Query_VLFCount = [string]::Format($Query_VLFCount, $FormatStringArray)
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
				'DatabaseName' = 'master'
				'SqlCommandText' = $Query_VLFCount
				'OutputAs' = 'DataTable'
			}

			$HighVLFDataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			foreach ($Row in $HighVLFDataTable[0]) {
				try {
					if ($Row.AdjustedVLFCount -gt $VLFCountThreshold) {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
							'DatabaseName' = $Row.DatabaseName
							'TotalVLFCount' = $Row.TotalVLFCount
						}

						switch ($Script:OutputMethod) {
							'ConsoleHost' {
								[SqlServerMaintenance.SqlLogFileVLFCount]$SummaryItem
							}
							Default {
								$VLFDataTable = Get-DatabaseTransactionLogInfoDataSet -ServerInstance $ServerInstance -DatabaseName $Row.DatabaseName

								$RecordXml = ConvertTo-RecordXML -InputObject $VLFDataTable.DataSet

								$EmailBody = Build-MailBody -Xml $RecordXml -SummaryItem $SummaryItem

								$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()
								$MailMessageParameters.Add('Subject', 'Transaction Log Non-Optimized')
								$MailMessageParameters.Add('Body', $EmailBody)

								Send-MailToolMessage @MailMessageParameters
							}
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Row.DatabaseName
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'Transaction Log Non-Optimized Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Transaction Log Non-Optimized Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlInstanceQueryStoreUsage {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.SqlQueryStore])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$FreeSpaceThreshold = 20
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Query Store Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			$Databases = $Databases.where({$_.QueryStoreOptions.DesiredState -ne 'Off'})

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to evaluate query store usage on database ""$Item"".  Database does not exist or query store not enabled on database or database not accessible on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				try {
					$QueryStoreOptions = $Database.QueryStoreOptions

					$SqlQueryStore = [SqlServerMaintenance.SqlQueryStore]::New()

					$SqlQueryStore.DatabaseName = $Database.Name
					$SqlQueryStore.CurrentStorageSizeInMB = $QueryStoreOptions.CurrentStorageSizeInMB
					$SqlQueryStore.MaxStorageSizeInMB = $QueryStoreOptions.MaxStorageSizeInMB
					$SqlQueryStore.DesiredState = $QueryStoreOptions.DesiredState
					$SqlQueryStore.ActualState = $QueryStoreOptions.ActualState
					$SqlQueryStore.ReadOnlyReason = $QueryStoreOptions.ReadOnlyReason

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$SqlQueryStore
						}
						Default {
							if ($SqlQueryStore.StorageAvailablePercent -lt $FreeSpaceThreshold -or $SqlQueryStore.ReadOnlyReason -gt 0 -or $SqlQueryStore.DesiredState -ne $SqlQueryStore.ActualState) {
								$SqlQueryStoreProperties = @(
									'CurrentStorageSizeInMB',
									'MaxStorageSizeInMB',
									'StorageAvailablePercent',
									'DesiredState',
									'ActualState',
									@{N='ReadOnlyReason';E={ $_.ReadOnlyReasonDescription }}
								)

								$XmlDocument = $SqlQueryStore | Select-Object $SqlQueryStoreProperties | ConvertTo-Xml -NoTypeInformation

								$SummaryItem = [ordered]@{
									'SqlInstance' = $SmoServerObject.Name
									'DatabaseName' = $Database.Name
								}

								$EmailBody = Build-MailBody -Xml $XmlDocument -SummaryItem $SummaryItem

								$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()
								$MailMessageParameters.Add('Subject', 'Storage Threshold for Query Store Exceeded')
								$MailMessageParameters.Add('Body', $EmailBody)

								Send-MailToolMessage @MailMessageParameters
							}
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Query Store Usage Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Query Store Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Get-SqlInstanceTDEStatus {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.TransparentDataEncryptionStatus])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName 'master'
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					if ($SqlConnection -is [Microsoft.Data.SqlClient.SqlConnection]) {
						Disconnect-SqlServerInstance -SqlConnection $SqlConnection
					}
				}
			}

			throw $_
		}

		$TDEStatusFormatString = "SELECT d.name AS DatabaseName
		,	CASE k.encryption_state
				WHEN 0 THEN 'No database encryption key present, no encryption'
				WHEN 1 THEN 'Unencrypted'
				WHEN 2 THEN 'Encryption in progress'
				WHEN 3 THEN 'Encrypted'
				WHEN 4 THEN 'Key change in progress'
				WHEN 5 THEN 'Decryption in progress'
				WHEN 6 THEN 'Protection change in progress'
				ELSE
					CASE d.state
						WHEN 0 THEN
							CASE WHEN k.encryptor_thumbprint IS NULL THEN 'No database encryption key present, no encryption' END
					END
			END AS EncryptionState
		,	k.percent_complete AS PercentComplete
		,   k.key_algorithm AS KeyAlgorithm
		,   k.encryptor_type AS EncryptorType
		,	k.key_length AS KeyLength
		,	TODATETIMEOFFSET(k.create_date, '+00:00') AS EncryptionKeyCreateDate
		,	TODATETIMEOFFSET(k.modify_date, '+00:00') AS EncryptionKeyModifyDate
		,	TODATETIMEOFFSET(k.regenerate_date, '+00:00') AS EncryptionKeyRegenerateDate
		,	TODATETIMEOFFSET(k.set_date, '+00:00') AS EncryptionDate{0}
		FROM sys.databases d
		LEFT JOIN sys.dm_database_encryption_keys k ON d.database_id = k.database_id
		WHERE d.database_id NOT IN (1, 3, 4){1}
		ORDER BY DatabaseName;"

		$TDEStatus2019AdditionalColumns = "`r`n`t`t,	k.encryption_scan_state_desc AS EncryptionScanSate
		,	TODATETIMEOFFSET(k.encryption_scan_modify_date, '+00:00') AS EncryptionScanModifyDate"

		$WhereClauseFormatString = "`r`n`t`t`tAND d.name = N'{0}'"
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommandText' = "SELECT SERVERPROPERTY('ProductVersion') AS ProductVersion;"
				'OutputAs' = 'DataRow'
			}

			$VersionDataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			[version]$SqlServerVersion = $VersionDataRow.ProductVersion

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$WhereClause = [string]::Format($WhereClauseFormatString, $DatabaseName)
			} else {
				$WhereClause = ''
			}

			if ($SqlServerVersion -ge [version]'15.0.0.0') {
				$SqlCommandText = [string]::Format($TDEStatusFormatString, $TDEStatus2019AdditionalColumns, $WhereClause)
			} else {
				$SqlCommandText = [string]::Format($TDEStatusFormatString, '', $WhereClause)
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommandText' = $SqlCommandText
				'OutputAs' = 'DataTable'
			}

			$TDEStatusDataTable = Get-SqlClientDataSet @SqlClientDataSetParameters

			foreach ($Row in $TDEStatusDataTable[0].Rows) {
				$Output = [SqlServerMaintenance.TransparentDataEncryptionStatus]::New()

				foreach ($ColumnName in $TDEStatusDataTable.Columns.ColumnName) {
					if ($Row.$ColumnName -isnot [System.DBNull]) {
						$Output.$ColumnName = $Row.$ColumnName
					}
				}

				$Output
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Get-SqlServerMaintenanceConfiguration {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low'
	)]

	[OutputType([PSCustomObject])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[SqlServerMaintenanceSetting]$SettingName
	)

	begin {
	}

	process {
		try {
			switch ($SettingName) {
				'SMTPSettings' {
					if ($Script:PSMConfig.Config.SmtpSettings.SmtpDeliveryMethod -eq 'Network') {
						if ($PSVersionTable.PSEdition -eq 'Core' -and $PSVersionTable.Platform -eq 'Unix') {
							$Output = [PSCustomObject][ordered]@{
								'SmtpDeliveryMethod' = $Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod
								'SmtpServer' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpServer
								'SmtpPort' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpPort
								'UseTls' = $Script:PSMConfig.Config.SMTPSettings.Network.UseTls
								'SmtpAuthenticationMethod' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method
								SmtpUsername = $null
								EncryptedBase64String = $null
								CertificatePath = $null
								KeyPath = $null
							}
						} else {
							$Output = [PSCustomObject][ordered]@{
								'SmtpDeliveryMethod' = $Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod
								'SmtpServer' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpServer
								'SmtpPort' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpPort
								'UseTls' = $Script:PSMConfig.Config.SMTPSettings.Network.UseTls
								'SmtpAuthenticationMethod' = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method
								SmtpUsername = $null
								EncryptedBase64String = $null
								Thumbprint = $null
							}
						}

						if ($Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method -eq 'Basic') {
							$Output.SmtpUsername = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpUsername
							$Output.EncryptedBase64String = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.EncryptedBase64String

							if ($PSVersionTable.PSEdition -eq 'Core' -and $PSVersionTable.Platform -eq 'Unix') {
								$Output.CertificatePath = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.CertificatePath
								$Output.KeyPath = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.KeyPath
							} else {
								$Output.Thumbprint = $Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.Thumbprint
							}
						}

						$Output
					} else {
						[PSCustomObject][ordered]@{
							'SmtpDeliveryMethod' = $Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod
							'PickupDirectoryPath' = $Script:PSMConfig.Config.SMTPSettings.PickupDirectory.Path
						}
					}
				}
				'EmailNotification' {
					[PSCustomObject][ordered]@{
						'SenderAddress' = $Script:PSMConfig.Config.EmailNotification.SenderAddress
						'RecipientAddress' = $Script:PSMConfig.Config.EmailNotification.Recipients.Recipient
					}
				}
				'AdminDatabase' {
					[PSCustomObject][ordered]@{
						'DatabaseName' = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
						'SchemaName' = $Script:PSMConfig.Config.AdminDatabase.SchemaName
					}
				}
				'Statistics' {
					foreach ($Statistic in $Script:PSMConfig.SelectNodes('./Config/AdminDatabase/Statistics/*')) {
						[PSCustomObject][ordered]@{
							'StatisticName' = $Statistic.LocalName
							'TableName' = $Statistic.TableName
							'RetentionInDays' = $Statistic.RetentionDays
						}
					}
				}
				'Tests' {
					foreach ($Test in $Script:PSMConfig.SelectNodes('./Config/AdminDatabase/Tests/*')) {
						[PSCustomObject][ordered]@{
							'TestName' = $Test.LocalName
							'TableName' = $Test.TableName
							'RetentionInDays' = $Test.RetentionDays
						}
					}
				}
				'SqlAgentAlerts' {
					[PSCustomObject][ordered]@{
						'TableName' = $Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.TableName
						'RetentionInDays' = $Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.RetentionDays
					}
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Unknown setting.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidArgument,
						$SettingName
					)
				}
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Initialize-SqlServerMaintenanceDatabase {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$AdminDatabase = $Script:PSMConfig.Config.AdminDatabase

			$DatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $AdminDatabase.DatabaseName
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$SchemaDDL_FormatString = "IF NOT EXISTS (
				SELECT name
				FROM sys.schemas
				WHERE name = N'{0}'
			)
				EXEC(N'CREATE SCHEMA [{0}] AUTHORIZATION [dbo]');"

		$PSManifestFile = $PSCommandPath -replace '.psm1$', '.psd1'

		$PrivateData = (Import-PowerShellDataFile -LiteralPath $PSManifestFile).PrivateData

		$DDL_FormatString = $PrivateData.MaintenanceDatabaseDDL.BaseDDL
	}

	process {
		try {
			if ($PSCmdlet.ShouldProcess($AdminDatabase.SchemaName, 'Create database schema')) {
				$DatabaseObject.ExecuteNonQuery([string]::Format($SchemaDDL_FormatString, $AdminDatabase.SchemaName))
			}

			$FormatStringArray = @(
				$AdminDatabase.SchemaName
				$AdminDatabase.DatabaseVersion.TableName
				$AdminDatabase.SqlAgentAlerts.TableName
				$AdminDatabase.Statistics.Backup.TableName
				$AdminDatabase.Statistics.ColumnStore.TableName
				$AdminDatabase.Statistics.Database.TableName
				$AdminDatabase.Statistics.FullTextIndex.TableName
				$AdminDatabase.Statistics.Index.TableName
				$AdminDatabase.Statistics.QueryStore.TableName
				$AdminDatabase.Statistics.TableStatistics.TableName
				$AdminDatabase.Tests.Backup.TableName
			)

			if ($PSCmdlet.ShouldProcess($DatabaseObject.Name, 'Create database tables')) {
				$DatabaseObject.ExecuteNonQuery([string]::Format($DDL_FormatString, $FormatStringArray))

				Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version '1.0.0' -Confirm:$false
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-CycleFullTextIndexLog {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			if ($SmoServerObject.IsFullTextInstalled -eq $false) {
				Write-Warning 'Full-Text is not installed.'

				return
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Cycle Full Text Index Log Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryString = 'SELECT
			SchemaName = s.name
		,	TableName = t.name
		,	CatalogName = c.name
		FROM sys.tables t
		INNER JOIN sys.schemas s ON t.schema_id = s.schema_id
		INNER JOIN sys.fulltext_indexes fi ON t.[object_id] = fi.[object_id]
		INNER JOIN sys.fulltext_catalogs c ON fi.fulltext_catalog_id = c.fulltext_catalog_id
		ORDER BY SchemaName
		,	TableName
		,	CatalogName;'
	}

	process {
		try {
			if ($SmoServerObject.IsFullTextInstalled -eq $false) {
				return
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({ $_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.name -NotIn @('master', 'tempdb', 'model')})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to cycle full text index log on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Performing full text index maintenance on database $Database."

				try {
					$FullTextIndexStats = $Database.ExecuteWithResults($QueryString)

					foreach ($Row in $FullTextIndexStats.Tables[0]) {
						try {
							$SqlNonQuery = [string]::Format("EXEC dbo.sp_fulltext_recycle_crawl_log @ftcat = N'{0}'", $Row.CatalogName)

							if ($PSCmdlet.ShouldProcess($Database.Name, 'Cycle full text catalog log')) {
								$Database.ExecuteNonQuery($SqlNonQuery)
							}
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError($ErrorRecord)
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'Cycle Full Text Index Catalog Log Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'Cycle Full Text Index Catalog Log Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Cycle Full Text Index Log Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-LogShipping {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Collections.Generic.List[SqlServerMaintenance.SqlLogShip]])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[LSOperation]$LSOperation,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, 4)]
		[int]$VerboseLevel = 3,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Management.Automation.RunSpaces.PSSession]$Session
	)

	begin {
		switch ($LSOperation) {
			'Backup' {
				$Query_LogShipping = 'SELECT
						LSID = primary_id
					,	primary_database
					,	ServerName = @@SERVERNAME
					FROM dbo.log_shipping_primary_databases
					ORDER BY primary_database;'
			}
			'Copy' {
				$Query_LogShipping = 'SELECT
						LSID = d.secondary_id
					,	s.primary_database
					,	d.secondary_database
					,	s.backup_destination_directory
					,	ServerName = @@SERVERNAME
					FROM dbo.log_shipping_secondary_databases d
					INNER JOIN dbo.log_shipping_secondary s ON d.secondary_id = s.secondary_id
					ORDER BY d.secondary_database;'
			}
			'Restore' {
				$Query_LogShipping = 'SELECT
						LSID = d.secondary_id
					,	s.primary_database
					,	d.secondary_database
					,	ServerName = @@SERVERNAME
					FROM dbo.log_shipping_secondary_databases d
					INNER JOIN dbo.log_shipping_secondary s ON d.secondary_id = s.secondary_id
					ORDER BY secondary_database;'
			}
		}

		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName 'master'
			}

			if ($PSVersionTable.PSEdition -ne 'Desktop') {
				$SqlClientDataSetParameters = @{
					'SqlConnection' = $SqlConnection
					'DatabaseName' = 'master'
					'SqlCommandText' = 'SELECT host_platform FROM sys.dm_os_host_info;'
					'OutputAs' = 'DataRow'
				}

				$SqlHostPlatform = Get-SqlClientDataSet @SqlClientDataSetParameters

				if ($PSVersionTable.Platform -ne 'Win32NT' -or $SqlHostPlatform.host_platform -ne 'Windows') {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Function is supported on Windows and SQL Server on Windows.'),
						'1',
						[System.Management.Automation.ErrorCategory]::NotImplemented,
						$SqlHostPlatform
					)
				}
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'DatabaseName' = 'msdb'
				'SqlCommandText' = $Query_LogShipping
				'OutputAs' = 'DataRow'
			}

			$LogShippingDatabases = Get-SqlClientDataSet @SqlClientDataSetParameters

			if ($LogShippingDatabases.Count -gt 0) {
				$ServerName = $LogShippingDatabases[0].ServerName
			} else {
				$ServerName = [System.Net.Dns]::GetHostName()
			}

			if ($PSBoundParameters.ContainsKey('Session')) {
				$SqlToolsPath = Get-SqlToolsPath -Session $Session
			} else {
				$SqlToolsPath = Get-SqlToolsPath

				if ($null -eq $SqlToolsPath -or -not $(Test-Path -Path $(Join-Path -Path $SqlToolsPath -ChildPath 'SqlLogShip.exe'))) {
					if ([Environment]::MachineName -ne $ServerName) {
						$Session = New-PSSession -ComputerName $ServerInstance -EnableNetworkAccess

						if ($Session -isnot [System.Management.Automation.RunSpaces.PSSession]) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Unable to create PSSession.'),
								'1',
								[System.Management.Automation.ErrorCategory]::ResourceUnavailable,
								$ServerInstance
							)
						}

						$SqlToolsPath = Get-SqlToolsPath -Session $Session
					} else {
						$SqlToolsPath = $null
					}
				}
			}

			if ($null -eq $SqlToolsPath) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('SQL Tools path not found.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$SqlToolsPath
				)
			}

			$CommandParameters = @{
				'ScriptBlock' = {
						param($Path)
						try {
							Join-Path -Path $Path -ChildPath 'SqlLogShip.exe' -Resolve
						}
						catch {
							throw $_
						}
					}
				'ArgumentList' = $SqlToolsPath
			}

			if ($Session -is [System.Management.Automation.RunSpaces.PSSession]) {
				$CommandParameters.Add('Session', $Session)
			}

			$SqlLogShipExecutable = Invoke-Command @CommandParameters
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $ServerName
						'DatabaseName' = $PrimaryDatabase
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', "SQL Log Shipping $LSOperation Failure")
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$LogShippingDatabases = $LogShippingDatabases.where({$_.primary_database -in $DatabaseName})

				if ($LogShippingDatabases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $LogShippingDatabases.primary_database})
				}

				foreach ($Item in $Collection) {
					Write-Warning "$Item does not exist or is not configured for log shipping on SQL server instance $ServerInstance."
				}
			}

			foreach ($LogShippingDatabase in $LogShippingDatabases) {
				try {
					$PrimaryDatabase = $LogShippingDatabase.primary_database

					Write-Verbose "Primary Database: $PrimaryDatabase"

					if ($LSOperation -eq 'Copy') {
						$BackupDestination = $LogShippingDatabase.backup_destination_directory

						[void][System.IO.Directory]::CreateDirectory($BackupDestination)
					}

					$FormatStringArray = @(
						$SqlLogShipExecutable,
						$LSOperation,
						$LogShippingDatabase.LSID,
						$LogShippingDatabase.ServerName,
						$VerboseLevel
					)

					$CommandString = [string]::Format('."{0}" -{1} {2} -Server {3} -verboselevel {4}', $FormatStringArray)

					$ScriptBlock = {
						param($CommandString)

						$Output = Invoke-Command -ScriptBlock ([scriptblock]::Create($CommandString))

						[PsCustomObject][Ordered]@{
							'ExitCode' = $LASTEXITCODE
							'Output' = $Output
						}
					}

					if ($PSCmdlet.ShouldProcess($PrimaryDatabase, 'Logship database')) {
						$CommandParameters = @{
							'ScriptBlock' = $ScriptBlock
							'ArgumentList' = $CommandString
						}

						if ($Session -is [System.Management.Automation.RunSpaces.PSSession]) {
							$CommandParameters.Add('Session', $Session)
						}

						$CmdOutput = Invoke-Command @CommandParameters

						$CmdOutputLines = $CmdOutput.Output.Split("`r`n")

						$OutputList = [System.Collections.Generic.List[SqlServerMaintenance.SqlLogShip]]::New()

						for ($i = 1; $i -lt $CmdOutputLines.Count - 2; $i++) {
							$OutputLine = [SqlServerMaintenance.SqlLogShip]::New()

							$OutputLine.DatabaseName = $PrimaryDatabase

							if ($CmdOutputLines[$i].Split("`t").Count -gt 1) {
								$OutputLine.DateTime = [DateTime]$CmdOutputLines[$i].Split("`t")[0]
								$OutputLine.Transcript = $CmdOutputLines[$i].Split("`t")[1]
							} else {
								$OutputLine.Transcript = $CmdOutputLines[$i]
							}

							$OutputList.Add($OutputLine)
						}

						$OutputList

						if ($CmdOutput.ExitCode -ne 0) {
							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError(
										[System.Management.Automation.ErrorRecord]::New(
											[Exception]::New('An error has occurred.  Check command output for errors.'),
											'1',
											[System.Management.Automation.ErrorCategory]::InvalidResult,
											$null
										)
									)
								}
								Default {
									$XmlDocument = $OutputList | Select-Object DateTime, Transcript | ConvertTo-Xml -NoTypeInformation

									$SummaryItem = [ordered]@{
										'SqlInstance' = $ServerName
										'DatabaseName' = $PrimaryDatabase
									}

									$EmailBody = Build-MailBody -Xml $XmlDocument -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()
									$MailMessageParameters.Add('Subject', "SQL Log Shipping $LSOperation Failure")
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerName
								'DatabaseName' = $PrimaryDatabase
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', "SQL Log Shipping $LSOperation Failure")
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}

					Start-Sleep -Seconds 5
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $ServerName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', "SQL Log Shipping $LSOperation Failure")
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
	}

	end {
	}
}

function Invoke-SqlBackupVerification {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'Default'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlInstance'
		)]
		[ValidateLength(1,128)]
		[string]$TestBackupSqlInstance = '.',

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlInstance'
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo[]]$BackupPath,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlInstance'
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo[]]$SqlInstanceBackupPath,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlConnection'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByInstancePath-SqlInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlConnection'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ByServerInstance-SqlInstance'
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ArgumentCompleter([ModuleArgumentCompleter])]
		[string]$TimeZoneId
	)

	begin {
		try {
			$TestsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$TestSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$TestTableName = $Script:PSMConfig.Config.AdminDatabase.Tests.Backup.TableName

			$ServerInstanceParameterSets = @('ByInstancePath-SqlInstance', 'ByServerInstance-SqlInstance', 'Default-SqlInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $TestBackupSqlInstance -DatabaseName $TestsDatabaseName
			}

			$SmoServerObject = Connect-SmoServer -SqlConnection $SqlConnection
			$SmoServerObject.ConnectionContext.StatementTimeout = 0

			$SqlServerName = $SmoServerObject.NetName

			if ($PSBoundParameters.ContainsKey('SqlInstanceBackupPath')) {
				[System.IO.DirectoryInfo[]]$BackupPath = $SqlInstanceBackupPath
			}

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Maintenance database not found.  Database is required for testing backups.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$TestsDatabaseName
				)
			}

			if ($SmoServerObject.HostPlatform -eq 'Windows') {
				if ([Environment]::MachineName -ne $SmoServerObject.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						if (-not $([System.Uri]$BackupPath.FullName).IsUnc) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Local backup paths are not supported for remote SQL instances.'),
								'1',
								[System.Management.Automation.ErrorCategory]::NotImplemented,
								$BackupPath
							)
						}
					} else {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Restoring backup of SQL Server on Windows from non-Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					}
				}
			} else {
				if ([Environment]::MachineName -ne $SmoServerObject.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Restoring backup of SQL Server on Linux from Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					}
				}
			}

			Remove-BackupTestDatabase -SmoServerObject $SmoServerObject -Confirm:$false

			if ($PSBoundParameters.ContainsKey('TimeZoneId')) {
				$TimeZoneInfo = [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
			} else{
				$TimeZoneInfo = Get-SqlServerTimeZone -SmoServerObject $SmoServerObject
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					if ($SqlConnection -is [Microsoft.Data.SqlClient.SqlConnection]) {
						Disconnect-SqlServerInstance -SqlConnection $SqlConnection
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Sql Backup Verification Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$Query_LastTested = "SELECT TOP(1) BackupDateTime AT TIME ZONE 'UTC' AS BackupDateTime
			,	BackupFileName
			,	TestStatus
			FROM [{0}].[{1}] t
			WHERE BackupFolder = N'{2}'
				AND BackupType = 'L'
				AND TestStatus IN ('F', 'S')
			ORDER BY t.BackupDateTime DESC;"

		$Query_FailedTests = "SELECT BackupFileName
			,	BackupType
			,	BackupDateTime
			FROM [{0}].[{1}]
			WHERE BackupFolder = N'{2}'
				AND BackupType IN ('D', 'F')
				AND TestStatus = 'F';"

		$Query_TestedBackups = "SELECT BackupFileName
			FROM [{0}].[{1}]
			WHERE TestStatus IS NOT NULL
				AND BackupFolder = N'{2}';"

		$Insert_BackupFile = "INSERT INTO [{0}].[{1}] (CollectionDate, BackupDateTime, ServerName, BackupFolder, BackupFileName, BackupType, BackupPosition, DatabaseGUID, DatabaseName, FirstLSN, LastLSN, CheckpointLSN, DatabaseBackupLSN)
			SELECT CollectionDate
			,	BackupDateTime
			,	ServerName
			,	BackupFolder
			,	BackupFileName
			,	BackupType
			,	BackupPosition
			,	DatabaseGUID
			,	DatabaseName
			,	FirstLSN
			,	LastLSN
			,	CheckpointLSN
			,	DatabaseBackupLSN
			FROM (
				VALUES (
					'{2}', '{3}', N'{4}', N'{5}', N'{6}', UPPER('{7}'), {8}, '{9}', N'{10}', '{11}', '{12}', '{13}', '{14}'
				)
			) v(CollectionDate, BackupDateTime, ServerName, BackupFolder, BackupFileName, BackupType, BackupPosition, DatabaseGUID, DatabaseName, FirstLSN, LastLSN, CheckpointLSN, DatabaseBackupLSN)
			WHERE NOT EXISTS (
				SELECT 1
				FROM [{0}].[{1}]
				WHERE BackupFolder = v.BackupFolder
					AND BackupFileName = v.BackupFileName
					AND BackupPosition = v.BackupPosition
			);"

		$Update_BackupFile = "UPDATE [{0}].[{1}]
			SET TestStatus = '{5}'
			,	TestDateTime = '{6}'
			WHERE BackupFolder = N'{2}'
				AND BackupFileName = N'{3}'
				AND BackupPosition = {4};"

		$DropTestDatabaseDDL = 'DROP DATABASE IF EXISTS [{0}];'

		$ProgressParameters = @{
			'Id' = 0
			'Activity' = 'Backup Folder'
			'Status' = [string]::Format('Folder {0} of {1}', 0, $BackupPath.Count)
			'CurrentOperation' = ''
			'PercentComplete' = 0
		}
	}

	process {
		try {
			foreach ($RootPath in $BackupPath) {
				try {
					$ProgressParameters.Status = [string]::Format('Folder {0} of {1}', $BackupPath.IndexOf($RootPath) + 1, $BackupPath.Count)
					$ProgressParameters.CurrentOperation = [string]::Format('Folder: {0}', $RootPath.FullName)
					$ProgressParameters.PercentComplete = $BackupPath.IndexOf($RootPath) / $BackupPath.Count * 100

					Write-Verbose $ProgressParameters.CurrentOperation
					Write-Progress @ProgressParameters

					if ($PSBoundParameters.ContainsKey('SqlInstanceBackupPath')) {
						[System.IO.DirectoryInfo[]]$InstanceFolders = $SqlInstanceBackupPath
					} elseif ($PSBoundParameters.ContainsKey('ServerInstance')) {
						[System.IO.DirectoryInfo[]]$InstanceFolders = Join-Path2 -Path $RootPath.FullName -ChildPath $ServerInstance -Resolve
					} else {
						[System.IO.DirectoryInfo[]]$InstanceFolders = [System.IO.Directory]::GetDirectories($RootPath, '*', [System.IO.SearchOption]::TopDirectoryOnly)
					}

					$ProgressParameters1 = @{
						'Id' = 1
						'ParentID' = 0
						'Activity' = 'Instance Folder'
						'Status' = [string]::Format('Folder {0} of {1}', 0, $InstanceFolders.Count)
						'CurrentOperation' = ''
						'PercentComplete' = 0
					}

					foreach ($InstanceFolder in $InstanceFolders) {
						try {
							$ProgressParameters1.Status = [string]::Format('Folder {0} of {1}', $InstanceFolders.IndexOf($InstanceFolder) + 1, $InstanceFolders.Count)
							$ProgressParameters1.CurrentOperation = [string]::Format('Instance Folder: {0}', $InstanceFolder.FullName)
							$ProgressParameters1.PercentComplete = $InstanceFolders.IndexOf($InstanceFolder) / $InstanceFolders.Count * 100

							Write-Verbose $ProgressParameters1.CurrentOperation
							Write-Progress @ProgressParameters1

							$DatabaseFolders = [System.Collections.Generic.List[System.IO.DirectoryInfo]]::New()

							if ($PSBoundParameters.ContainsKey('DatabaseName')) {
								foreach ($FolderName in $DatabaseName) {
									$FolderName = Invoke-ReplaceInvalidCharacter -InputString $FolderName

									$Path = Join-Path2 -Path $InstanceFolder -ChildPath $FolderName -Resolve

									$DatabaseFolders.Add([System.IO.DirectoryInfo]$Path)
								}
							} else {
								$DatabaseFolders.AddRange([System.IO.DirectoryInfo[]]$([System.IO.Directory]::GetDirectories($InstanceFolder, '*', [System.IO.SearchOption]::TopDirectoryOnly)))
							}

							$ProgressParameters2 = @{
								'Id' = 2
								'ParentID' = 1
								'Activity' = 'Database Backup Folder'
								'Status' = [string]::Format('Database {0} of {1}', 0, $DatabaseFolders.Count)
								'CurrentOperation' = ''
								'PercentComplete' = 0
							}

							foreach ($DatabaseFolder in $DatabaseFolders) {
								try {
									$ProgressParameters2.Status = [string]::Format('Database {0} of {1}', $DatabaseFolders.IndexOf($DatabaseFolder) + 1, $DatabaseFolders.Count)
									$ProgressParameters2.CurrentOperation = [string]::Format('Database Folder: {0}', $DatabaseFolder.FullName)
									$ProgressParameters2.PercentComplete = $DatabaseFolders.IndexOf($DatabaseFolder) / $DatabaseFolders.Count * 100

									Write-Verbose $ProgressParameters2.CurrentOperation
									Write-Progress @ProgressParameters2

									$TestRecoveryDatabaseName = 'TestRecovery_' + [Guid]::NewGuid().ToString()

									[SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFiles = Get-SqlBackupFile -Path $DatabaseFolder

									$FormatStringArray = @(
										$TestSchemaName,
										$TestTableName,
										$DatabaseFolder
									)

									$SqlClientDataSetParameters = @{
										'SqlConnection' = $SqlConnection
										'SqlCommandText' = [string]::Format($Query_FailedTests, $FormatStringArray)
										'OutputAs' = 'DataRow'
									}

									$FailedTests = Get-SqlClientDataSet @SqlClientDataSetParameters

									if (@($FailedTests).Count -gt 0) {
										[SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFiles = $SqlBackupFiles.where({$_.Name -NotIn $FailedTests.BackupFileName})

										if (@($FailedTests).where({$_.BackupType -eq 'F'}).Count -gt 0) {
											$LastFullFailureDateTime = @($FailedTests).where({$_.BackupType -eq 'F'}) | Measure-Object -Property BackupDateTime -Maximum

											$NextFullBackup = $SqlBackupFiles.where({$_.BackupType -eq 'Full' -and $_.BackupDate -gt $LastFullFailureDateTime.Maximum}) | Sort-Object -Property BackupDate | Select-Object -First 1

											if ($null -eq $NextFullBackup) {
												$OrphanedDiffBackups = $SqlBackupFiles.where({$_.BackupType -eq 'Diff' -and $_.BackupDate -gt $LastFullFailureDateTime.Maximum})
											} else {
												$OrphanedDiffBackups = $SqlBackupFiles.where({$_.BackupType -eq 'Diff' -and $_.BackupDate -gt $LastFullFailureDateTime.Maximum -and $_.BackupDate -lt $NextFullBackup.BackupDate})
											}

											if ($OrphanedDiffBackups.Count -gt 0) {
												[SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFiles = $SqlBackupFiles.where({$_.Name -NotIn $OrphanedDiffBackups.Name})
											}
										}
									}

									#Region Get Backup File List
									$BackupFileInfo = [System.Collections.Generic.List[SqlServerMaintenance.BackupFileInfo]]::New()

									$LastDatabaseBackup = $SqlBackupFiles.where({$_.Extension -in @('.bak', '.dif')}) | Measure-Object -Property BackupDate -Maximum

									if ($null -eq $LastDatabaseBackup) {
										throw [System.Management.Automation.ErrorRecord]::New(
											[Exception]::New('Backup file not found.'),
											'1',
											[System.Management.Automation.ErrorCategory]::ObjectNotFound,
											$DatabaseFolder.FullName
										)
									}

									$LastDatabaseBackupFile = $SqlBackupFiles.where({$_.Extension -in @('.bak', '.dif') -and $_.BackupDate -eq $LastDatabaseBackup.Maximum})

									$LastDatabaseBackupFileInfo = [System.IO.FileInfo]@($LastDatabaseBackupFile.FullName)[0]

									$FormatStringArray = @(
										$TestSchemaName,
										$TestTableName,
										$DatabaseFolder
									)

									$SqlClientDataSetParameters = @{
										'SqlConnection' = $SqlConnection
										'SqlCommandText' = [string]::Format($Query_LastTested, $FormatStringArray)
										'OutputAs' = 'DataRow'
									}

									$LastLogBackupTest = Get-SqlClientDataSet @SqlClientDataSetParameters

									if ($LastLogBackupTest.Count -eq 0) {
										#Region SimpleRecovery or New Untested Database
										$FullBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak'}) | Sort-Object -Property BackupDate

										$FullBackupGroups = $FullBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name

										foreach ($FullBackup in $FullBackupGroups) {
											try {
												$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($FullBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
											}
											catch {
												Write-Verbose "Unable to read backup header.  Skipping file $(@($FullBackup.Group.Name)[0])."

												continue
											}

											if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
												Write-Verbose "Incomplete backup found in $(@($FullBackup.Group.Name)[0]) at position $($FullBackupHeader.Position)"

												continue
											}

											if ($FullBackupHeader[0].IsCopyOnly) {
												$FirstFullBackupFile = $null
											} else {
												$FirstFullBackupFile = $FullBackup

												break
											}
										}

										if ($null -eq $FullBackups -or $null -eq $FirstFullBackupFile) {
											throw [System.Management.Automation.ErrorRecord]::New(
												[Exception]::New('Full backup file not found.'),
												'1',
												[System.Management.Automation.ErrorCategory]::ObjectNotFound,
												$DatabaseFolder.FullName
											)
										}

										$TargetTransactionLogs = $SqlBackupFiles.where({$_.Extension -eq '.trn' -and $_.BackupDate -ge @($FirstFullBackupFile.Group.BackupDate)[0] -and $_.BackupDate -le $LastDatabaseBackupFileInfo.LastWriteTimeUtc})

										if ($TargetTransactionLogs.Count -gt 0) {
											$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$FirstFullBackupFile.Group)

											$FirstTransactionLogBackup = $TargetTransactionLogs | Measure-Object -Property BackupDate -Minimum

											$FirstTransactionLogBackupFile = $TargetTransactionLogs.where({$_.BackupDate -eq $FirstTransactionLogBackup.Minimum})

											$TargetDiffs = $SqlBackupFiles.where({$_.Extension -eq '.dif' -and $_.BackupDate -gt @($FirstFullBackupFile.Group.BackupDate)[0] -and $_.BackupDate -le $FirstTransactionLogBackupFile.BackupDate })

											$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$TargetDiffs)
											$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$TargetTransactionLogs)
										} else {
											$FullBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak'}) | Sort-Object -Property BackupDate -Descending

											$FullBackupGroups = $FullBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

											foreach ($FullBackup in $FullBackupGroups) {
												try {
													$BackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($FullBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
												}
												catch {
													Write-Verbose "Unable to read backup header.  Skipping file $(@($FullBackup.Group.Name)[0])."

													continue
												}

												if ($BackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $BackupHeader[0].BackupTypeDescription) {
													Write-Verbose "Incomplete backup found in $(@($FullBackup.Group.Name)[0]) at position $($BackupHeader.Position)"

													continue
												}

												if ($BackupHeader[0].IsCopyOnly) {
													$LastFullBackupFile = $null
												} else {
													$LastFullBackupFile = $FullBackup

													break
												}
											}

											if ($BackupHeader.RecoveryModel -eq 'SIMPLE') {
												$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$LastFullBackupFile.Group)

												$LastDiffBackup = $SqlBackupFiles.where({$_.Extension -eq '.dif' -and $_.BackupDate -gt @($LastFullBackupFile.Group.BackupDate)[0]}) | Measure-Object -Property BackupDate -Maximum

												if ($null -ne $LastDiffBackup) {
													$LastDiffBackupFile = $SqlBackupFiles.where({$_.Extension -eq '.dif' -and $_.BackupDate -eq $LastDiffBackup.Maximum})

													if ($LastDiffBackupFile.Count -gt 0) {
														$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$LastDiffBackupFile)
													}
												}
											} else {
												$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$FirstFullBackupFile.Group)
											}
										}
										#EndRegion
									} else {
										switch ($LastLogBackupTest.TestStatus) {
											'F' {
												#Region Failed Backup
												[SqlServerMaintenance.BackupFileInfo[]]$NextBackups = $SqlBackupFiles.where({$_.Extension -In ('.bak', '.dif') -and $_.BackupDate -gt $LastLogBackupTest.BackupDateTime}) | Sort-Object -Property BackupDate

												if ($NextBackups.Count -eq 0) {
													throw [System.Management.Automation.ErrorRecord]::New(
														[Exception]::New("No database backup exists following the failed transaction log restore.  A database backup must exist in folder $($DatabaseFolder.FullName) following the failed transaction log failure at $($LastLogBackupTest.BackupDateTime)."),
														'1',
														[System.Management.Automation.ErrorCategory]::ObjectNotFound,
														$DatabaseFolder.FullName
													)
												}

												$NextBackupGroups = $NextBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name

												foreach ($NextBackup in $NextBackupGroups) {
													if (@($NextBackup.Group.Extension)[0] -eq '.dif') {
														$NextBackupFile = $NextBackup

														break
													} else {
														try {
															$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($NextBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
														}
														catch {
															Write-Verbose "Unable to read backup header.  Skipping file $(@($NextBackup.Group.Name)[0])."

															continue
														}

														if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
															Write-Verbose "Incomplete backup found in $(@($NextBackup.Group.Name)[0]) at position $($FullBackupHeader[0].Position)"

															continue
														}

														if ($FullBackupHeader[0].IsCopyOnly) {
															$NextBackupFile = $null
														} else {
															$NextBackupFile = $NextBackup

															break
														}
													}
												}

												if (@($NextBackupFile.Group.Extension)[0] -eq '.dif') {
													$PreviousFullBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak' -and $_.BackupDate -lt @($NextBackupFile.Group.BackupDate)[0]}) | Sort-Object -Property BackupDate -Descending

													$PreviousFullBackupGroups = $PreviousFullBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

													foreach ($PreviousFullBackup in $PreviousFullBackupGroups) {
														try {
															$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($PreviousFullBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
														}
														catch {
															Write-Verbose "Unable to read backup header.  Skipping file $(@($PreviousFullBackup.Group.Name)[0])."

															continue
														}

														if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
															Write-Verbose "Incomplete backup found in $(@($PreviousFullBackup.Group.Name)[0]) at position $($FullBackupHeader[0].Position)"

															continue
														}

														if ($FullBackupHeader[0].IsCopyOnly -eq $false) {
															$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$PreviousFullBackup.Group)

															break
														}
													}
												}

												$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$NextBackupFile.Group)
												$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]($SqlBackupFiles.where({$_.Extension -eq '.trn' -and $_.BackupDate -gt @($NextBackupFile.Group.BackupDate)[0] -and $_.BackupDate -le $LastDatabaseBackupFileInfo.LastWriteTimeUtc})))
												#EndRegion
											}
											'S' {
												$FirstUntestedLogBackup = $SqlBackupFiles.where({$_.Extension -eq '.trn' -and $_.BackupDate -gt $LastLogBackupTest.BackupDateTime}) | Measure-Object -Property BackupDate -Minimum

												if ($null -eq $FirstUntestedLogBackup) {
													#Region No Untested Log Backups
													$NextBackups = $SqlBackupFiles.where({$_.Extension -In ('.bak', '.dif') -and $_.BackupDate -gt $LastLogBackupTest.BackupDateTime}) | Sort-Object -Property BackupDate

													$NextBackupGroups = $NextBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name

													foreach ($NextBackup in $NextBackupGroups) {
														try {
															$BackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($NextBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
														}
														catch {
															Write-Verbose "Unable to read backup header.  Skipping file $(@($NextBackup.Group.Name)[0])."

															continue
														}

														if ($BackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $BackupHeader[0].BackupTypeDescription) {
															Write-Verbose "Incomplete backup found in $(@($NextBackup.Group.Name)[0]) at position $($BackupHeader[0].Position)"

															continue
														}

														if (@($NextBackup.Group.Extension)[0] -eq '.dif') {
															$NextDatabaseBackupFile = $NextBackup

															break
														} else {
															if ($BackupHeader[0].IsCopyOnly) {
																$NextDatabaseBackupFile = $null
															} else {
																$NextDatabaseBackupFile = $NextBackup

																break
															}
														}
													}

													if ($null -ne $NextBackups -and $BackupHeader.RecoveryModel -eq 'SIMPLE') {
														if (@($NextDatabaseBackupFile.Group.Extension)[0] -eq '.dif') {
															$PreviousBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak' -and $_.BackupDate -lt @($NextDatabaseBackupFile.Group.BackupDate)[0]}) | Sort-Object -Property BackupDate -Descending

															$PreviousBackupGroups = $PreviousBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

															foreach ($PreviousBackup in $PreviousBackupGroups) {
																try {
																	$BackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($PreviousBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
																}
																catch {
																	Write-Verbose "Unable to read backup header.  Skipping file $($PreviousBackup.Name)."

																	continue
																}

																if ($BackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $BackupHeader[0].BackupTypeDescription) {
																	Write-Verbose "Incomplete backup found in $(@($NextBackup.Group.Name)[0]) at position $($BackupHeader[0].Position)"

																	continue
																}

																if ($BackupHeader[0].IsCopyOnly -eq $false) {
																	$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$PreviousBackup.Group)

																	break
																}
															}
														}
													}
													#EndRegion
												} else {
													#Region Untested Log Backups
													$FirstUntestedLogBackupFile = $SqlBackupFiles.where({$_.Extension -eq '.trn' -and $_.BackupDate -eq $FirstUntestedLogBackup.Minimum})

													$PreviousBackups = $SqlBackupFiles.where({$_.Extension -In ('.bak', '.dif') -and $_.BackupDate -le $FirstUntestedLogBackupFile.BackupDate})

													if ($PreviousBackups.Count -eq 0) {
														if ($null -ne $FirstUntestedLogBackupFile) {
															Write-Warning "Missing database backups prior to $($FirstUntestedLogBackupFile.BackupDateTime) in folder $($DatabaseFolder.FullName)."
														}

														$PreviousBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak'}) | Sort-Object -Property BackupDate

														$PreviousBackupGroups = $PreviousBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name

														foreach ($PreviousBackup in $PreviousBackupGroups) {
															try {
																$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($PreviousBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
															}
															catch {
																Write-Verbose "Unable to read backup header.  Skipping file $(@($PreviousBackup.Group.Name)[0])."

																continue
															}

															if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
																Write-Verbose "Incomplete backup found in $(@($PreviousBackup.Group.Name)[0]) at position $($FullBackupHeader[0].Position)"

																continue
															}

															if ($FullBackupHeader[0].IsCopyOnly) {
																$PreviousBackupFile = $null
															} else {
																$PreviousBackupFile = $PreviousBackup

																break
															}
														}
													} else {
														$PreviousBackups = $PreviousBackups | Sort-Object -Property BackupDate -Descending

														$PreviousBackupGroups = $PreviousBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

														foreach ($PreviousBackup in $PreviousBackupGroups) {
															try {
																$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($PreviousBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
															}
															catch {
																Write-Verbose "Unable to read backup header.  Skipping file $(@($PreviousBackup.Group.Name)[0])."

																continue
															}

															if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
																Write-Verbose "Incomplete backup found in $(@($PreviousBackup.Group.Name)[0]) at position $($FullBackupHeader[0].Position)"

																continue
															}

															if ($FullBackupHeader[0].IsCopyOnly) {
																$PreviousBackupFile = $null
															} else {
																$PreviousBackupFile = $PreviousBackup

																break
															}
														}
													}

													if (@($PreviousBackupFile.Group.Extension)[0] -eq '.dif') {
														$PreviousFullBackups = $SqlBackupFiles.where({$_.Extension -eq '.bak' -and $_.BackupDate -lt @($PreviousBackupFile.Group.BackupDate)[0]}) | Sort-Object -Property BackupDate -Descending

														$PreviousFullBackupGroups = $PreviousFullBackups | Group-Object -Property BackupFamily | Sort-Object -Property Name -Descending

														foreach ($PreviousFullBackup in $PreviousFullBackupGroups) {
															try {
																$FullBackupHeader = Get-SmoBackupHeader -DatabaseBackupPath @($PreviousFullBackup.Group.FullName)[0] -SmoServerObject $SmoServerObject
															}
															catch {
																Write-Verbose "Unable to read backup header.  Skipping file $(@($PreviousFullBackup.Group.Name)[0])."

																continue
															}

															if ($FullBackupHeader[0].BackupName -eq '*** INCOMPLETE ***' -and $null -eq $FullBackupHeader[0].BackupTypeDescription) {
																Write-Verbose "Incomplete backup found in $(@($PreviousFullBackup.Group.Name)[0]) at position $($FullBackupHeader[0].Position)"

																continue
															}

															if ($FullBackupHeader[0].IsCopyOnly) {
																$PreviousFullBackupFile = $null
															} else {
																$PreviousFullBackupFile = $PreviousFullBackup

																break
															}
														}

														$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$PreviousFullBackupFile.Group)
														$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$PreviousBackupFile.Group)
													} else {
														$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]$PreviousBackupFile.Group)
													}

													$BackupFileInfo.AddRange([SqlServerMaintenance.BackupFileInfo[]]($SqlBackupFiles.where({$_.Extension -eq '.trn' -and $_.BackupDate -ge @($PreviousBackupFile.Group.BackupDate)[0] -and $_.BackupDate -le $LastDatabaseBackupFileInfo.LastWriteTimeUtc})))
													#EndRegion
												}
											}
											Default {
												throw [System.Management.Automation.ErrorRecord]::New(
													[Exception]::New('Unknown test status.'),
													'1',
													[System.Management.Automation.ErrorCategory]::InvalidData,
													$LastLogBackupTest.TestStatus
												)
											}
										}

										if ($BackupFileInfo.Count -eq 0) {
											Write-Verbose 'No untested backups found.'

											Continue
										}
									}
									#EndRegion

									#Region Log Orphaned Backups
									$OrphanedBackups = [System.Collections.Generic.List[SqlServerMaintenance.BackupFileInfo]]::New()

									if (Test-Path -Path Variable:OrphanedDiffBackups) {
										$OrphanedBackups.AddRange([SqlServerMaintenance.BackupFileInfo[]]$OrphanedDiffBackups)
									}

									if ($LastLogBackupTest.Count -gt 0) {
										if ($LastLogBackupTest.TestStatus -eq 'F') {
											$OrphanedBackups.AddRange([SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFiles.where({$_.FullName -NotIn $BackupFileInfo.FullName -and $_.BackupDate -gt $LastLogBackupTest.BackupDateTime -and $_.BackupDate -lt $NextBackup.Group.BackupDate}))
										}
									}

									foreach ($OrphanedBackup in $OrphanedBackups) {
										try {
											$BackupHeaders = Get-SmoBackupHeader -DatabaseBackupPath $OrphanedBackup.FullName -SmoServerObject $SmoServerObject
										}
										catch {
											Write-Verbose "Unable to read backup header.  Skipping file $($OrphanedBackup.Name)."

											continue
										}

										foreach ($BackupHeader in $BackupHeaders) {
											$FormatStringArray = @(
												$TestSchemaName,
												$TestTableName,
												[DateTimeOffset]::Now.ToSTring(),
												$OrphanedBackup.BackupDate,
												$InstanceFolder.Name,
												$DatabaseFolder,
												$OrphanedBackup.Name,
												$OrphanedBackup.BackupType.SubString(0, 1).ToUpper(),
												$BackupHeader.Position,
												$BackupHeader.BindingID.Guid,
												$BackupHeader.DatabaseName,
												$BackupHeader.FirstLSN,
												$BackupHeader.LastLSN,
												$BackupHeader.CheckpointLSN,
												$BackupHeader.DatabaseBackupLSN
											)

											$SqlClientNonQueryParameters = @{
												'SqlConnection' = $SqlConnection
												'SqlCommandText' = [string]::Format($Insert_BackupFile, $FormatStringArray)
											}

											[void](Invoke-SqlClientNonQuery @SqlClientNonQueryParameters)

											$FormatStringArray = @(
												$TestSchemaName,
												$TestTableName,
												$DatabaseFolder,
												$OrphanedBackup.Name,
												$BackupHeader.Position,
												'O',
												[DateTimeOffset]::Now.ToSTring()
											)

											$SqlClientNonQueryParameters = @{
												'SqlConnection' = $SqlConnection
												'SqlCommandText' = [string]::Format($Update_BackupFile, $FormatStringArray)
											}

											[void](Invoke-SqlClientNonQuery @SqlClientNonQueryParameters)
										}
									}
									#EndRegion

									#Region Build Restore DDL
									$FormatStringArray = @(
										$TestSchemaName,
										$TestTableName,
										$DatabaseFolder
									)

									$SqlClientDataSetParameters = @{
										'SqlConnection' = $SqlConnection
										'SqlCommandText' = [string]::Format($Query_TestedBackups, $FormatStringArray)
										'OutputAs' = 'DataRow'
									}

									$TestedBackups = Get-SqlClientDataSet @SqlClientDataSetParameters

									if (@($TestedBackups).Count -gt 0) {
										if ($BackupFileInfo.where({$_.Name -NotIn $TestedBackups.BackupFileName}).Count -eq 0) {
											Write-Verbose 'No untested backups found.'

											Continue
										}
									}

									$DatabaseRecoveryParameters = @{
										'SmoServerObject' = $SmoServerObject
										'BackupFileInfo' = $BackupFileInfo
										'NewDatabaseName' = $TestRecoveryDatabaseName
										'TimeZoneId' = $TimeZoneInfo.Id
									}

									[SqlServerMaintenance.Restore[]]$DatabaseRecovery = Get-DatabaseRecovery @DatabaseRecoveryParameters -SkipLogChainCheck -NoRecovery

									foreach ($RecoveryItem in $DatabaseRecovery) {
										$BackupFile = $BackupFileInfo.where({$_.Name -eq $RecoveryItem.BackupFileName.Name})

										$FormatStringArray = @(
											$TestSchemaName,
											$TestTableName,
											[DateTimeOffset]::Now.ToSTring(),
											$BackupFile.BackupDate.ToString(),
											$InstanceFolder.Name,
											$DatabaseFolder,
											$RecoveryItem.BackupFileName.Name,
											$BackupFile.BackupType.SubString(0, 1).ToUpper(),
											$RecoveryItem.BackupPosition,
											$RecoveryItem.DatabaseGUID,
											$RecoveryItem.BackupDatabaseName,
											$RecoveryItem.FirstLSN,
											$RecoveryItem.LastLSN,
											$RecoveryItem.CheckpointLSN,
											$RecoveryItem.DatabaseBackupLSN
										)

										$SqlClientNonQueryParameters = @{
											'SqlConnection' = $SqlConnection
											'SqlCommandText' = [string]::Format($Insert_BackupFile, $FormatStringArray)
										}

										[void](Invoke-SqlClientNonQuery @SqlClientNonQueryParameters)
									}
									#EndRegion

									#Region Test Backup Files
									$RestoreStatus = $null

									Write-Verbose "Restoring to: $TestRecoveryDatabaseName"

									$ProgressParameters3 = @{
										'Id' = 3
										'ParentID' = 2
										'Activity' = 'Restoring Database'
										'Status' = [string]::Format('Restore {0} of {1}', 0, 1)
										'CurrentOperation' = ''
										'PercentComplete' = 0
									}

									foreach ($RecoveryItem in $DatabaseRecovery) {
										try {
											$ProgressParameters3.Status = [string]::Format('Restore {0} of {1}', $DatabaseRecovery.IndexOf($RecoveryItem) + 1, $DatabaseRecovery.Count)
											$ProgressParameters3.CurrentOperation = [string]::Format('Restoring: {0}', $RecoveryItem.BackupFileName.Name)
											$ProgressParameters3.PercentComplete = $DatabaseRecovery.IndexOf($RecoveryItem) / $DatabaseRecovery.Count * 100

											Write-Verbose $ProgressParameters3.CurrentOperation
											Write-Progress @ProgressParameters3

											$RestoreStatus = 'S'

											[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $RecoveryItem.RestoreDML -CommandTimeout 0)
										}
										catch {
											$ErrorRecord = $_

											switch ($ErrorRecord.Exception.InnerException.Errors) {
												{$_.Number -in @(3201, 3257)} {
													$RestoreStatus = 'E'

													break
												}
												Default {
													$RestoreStatus = 'F'
												}
											}

											switch ($Script:OutputMethod) {
												'ConsoleHost' {
													$PSCmdlet.WriteError(
														[System.Management.Automation.ErrorRecord]::New(
															[Exception]::New('Failed to restore backup file.'),
															'1',
															[System.Management.Automation.ErrorCategory]::InvalidResult,
															$RecoveryItem.BackupFileName.Name
														)
													)
												}
												Default {
													$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

													$SummaryItem = [ordered]@{
														'SqlInstance' = $SqlServerName
														'BackupFileName' = $RecoveryItem.BackupFileName.Name
													}

													$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

													$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

													$MailMessageParameters.Add('Subject', 'SQL Backup Verification Failure')
													$MailMessageParameters.Add('Body', $EmailBody)

													Send-MailToolMessage @MailMessageParameters
												}
											}
										}

										if ($RestoreStatus -ne 'E') {
											foreach ($BackupFileName in $RecoveryItem.BackupFileName) {
												$FormatStringArray = @(
													$TestSchemaName,
													$TestTableName,
													$DatabaseFolder,
													$BackupFileName.Name,
													$RecoveryItem.BackupPosition,
													$RestoreStatus,
													[DateTimeOffset]::Now.ToSTring()
												)

												$SqlClientNonQueryParameters = @{
													'SqlConnection' = $SqlConnection
													'SqlCommandText' = [string]::Format($Update_BackupFile, $FormatStringArray)
												}

												[void](Invoke-SqlClientNonQuery @SqlClientNonQueryParameters)
											}
										}

										if ($RestoreStatus -ne 'S') {
											break
										}
									}
									#EndRegion
								}
								catch {
									$ErrorRecord = $_

									switch ($Script:OutputMethod) {
										'ConsoleHost' {
											$PSCmdlet.WriteError($ErrorRecord)
										}
										Default {
											$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

											$SummaryItem = [ordered]@{
												'SqlInstance' = $SqlServerName
											}

											if (Test-Path -Path Variable:\ErrorBackupFileName) {
												$SummaryItem.Add('BackupFileName', $ErrorBackupFileName)
											} else {
												$SummaryItem.Add('BackupFolderName', $DatabaseFolder.FullName)
											}

											$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

											$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

											$MailMessageParameters.Add('Subject', 'SQL Backup Verification Failure')
											$MailMessageParameters.Add('Body', $EmailBody)

											Send-MailToolMessage @MailMessageParameters
										}
									}
								}
								finally {
									Write-Progress -Id 3 -Activity 'Restoring Database' -Completed

									if (Test-Path -Path Variable:\ErrorBackupFileName) {
										Remove-Variable -Name ErrorBackupFileName
									}

									Write-Verbose "Removing Database $TestRecoveryDatabaseName."

									$SqlClientNonQueryParameters = @{
										'SqlConnection' = $SqlConnection
										'SqlCommandText' = [string]::Format($DropTestDatabaseDDL, $TestRecoveryDatabaseName)
									}

									[void](Invoke-SqlClientNonQuery @SqlClientNonQueryParameters)
								}
							}
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError($ErrorRecord)
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SqlServerName
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Backup Verification Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
						finally {
							Write-Progress -Id 2 -Activity 'Database Backup Folder' -Completed
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SqlServerName
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Backup Verification Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
				finally {
					Write-Progress -Id 1 -Activity 'Instance Folder' -Completed
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlServerName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Backup Verification Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			Write-Progress -Id 0 -Activity 'Backup Folder' -Completed

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceBackup {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'Default-ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.Backup])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[BackupType]$BackupType,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'CopyOnly-SmoServerObject'
		)]
		[switch]$CopyOnly,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'TailLog-SmoServerObject'
		)]
		[switch]$TailLog,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[ValidateRange(1, 100)]
		[int]$DiffBackupThreshold = 60
	)

	begin {
		$CopyOnly = $PSBoundParameters['CopyOnly']

		try {
			$ServerInstanceParameterSets = @('CopyOnly-ServerInstance', 'Default-ServerInstance', 'TailLog-ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			[System.IO.DirectoryInfo]$BackupPath = $SmoServerObject.Settings.BackupDirectory

			if ($SmoServerObject.HostPlatform -eq 'Windows') {
				if ([Environment]::MachineName -ne $SmoServerObject.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						if (-not $([System.Uri]$BackupPath.FullName).IsUnc) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Local backup paths are not supported for remote SQL instances.'),
								'1',
								[System.Management.Automation.ErrorCategory]::NotImplemented,
								$BackupPath
							)
						}
					} else {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Backup of SQL Server on Windows from non-Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					}
				}
			} else {
				if ([Environment]::MachineName -ne $SmoServerObject.NetName) {
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Backup of SQL Server on Linux from Windows host is not supported.'),
							'1',
							[System.Management.Automation.ErrorCategory]::NotImplemented,
							$BackupPath
						)
					} else {
						if (-not $(Test-Path -LiteralPath $BackupPath -PathType Container)) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Backup path must be mounted on local file system.'),
								'1',
								[System.Management.Automation.ErrorCategory]::ObjectNotFound,
								$BackupPath
							)
						}
					}
				}
			}

			$RetainDays = $SmoServerObject.Configuration.MediaRetention.RunValue

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.Backup.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Backup Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$Query_PreferredReplica = 'SELECT name FROM sys.databases WHERE sys.fn_hadr_backup_is_preferred_replica([name]) = 1;'
		$Query_Modified = 'SELECT ModifiedSizeMB = SUM(modified_extent_page_count) * 8 / 1024.
			,	ModifiedPercent = 100.0 * SUM(modified_extent_page_count) / SUM(allocated_extent_page_count)
			FROM sys.dm_db_file_space_usage;'
		$Query_LogShippingPrimary = 'SELECT Name = primary_database FROM msdb.dbo.log_shipping_monitor_primary;'
		$Query_DatabaseRecoveryStatus = "SELECT s.database_id
			, DB_NAME(s.database_id) AS DatabaseName
			,	s.database_guid
			,	bs.backup_set_id
			,	s.last_log_backup_lsn
			,	CASE WHEN rh.restore_date > bs.backup_finish_date THEN 1 ELSE 0 END AS IsReplaced
			FROM master.sys.database_recovery_status s
			OUTER APPLY (
				SELECT TOP(1) backup_set_id
				,	backup_finish_date
				FROM msdb.dbo.backupset
				WHERE type IN ('D', 'F')
					AND is_copy_only = 0
					AND server_name = @@SERVERNAME
					AND database_guid = s.database_guid
				ORDER BY backup_finish_date DESC
			) bs
			OUTER APPLY (
				SELECT TOP(1) *
				FROM msdb.dbo.restorehistory
				WHERE restore_type IN ('D', 'F', 'G')
					AND destination_database_name = DB_NAME(s.database_id)
					AND replace = 1
				ORDER BY restore_date DESC
			) rh;"
		$Query_DifferentialBaseTime = "SELECT DB_NAME()
			,	name
			,	differential_base_time
			FROM sys.database_files
			WHERE type_desc = 'ROWS'
				AND is_read_only = 0
				AND differential_base_time < '{0}';"
		$Query_BackupStatistics = "INSERT INTO [{0}].[{1}] (CollectionDate, DatabaseName, DatabaseGUID, MediaName, BackupType, Pages, Seconds, MBPerSecond)
			VALUES (SYSDATETIMEOFFSET(), N'{2}', CAST('{3}' AS UNIQUEIDENTIFIER), N'{4}', '{5}', {6}, {7}, {8});"
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.IsDatabaseSnapshot -eq $false -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$DataTable = ($SmoServerObject.Databases['master'].ExecuteWithResults($Query_PreferredReplica)).Tables[0]

				[string[]]$PreferredReplicas = $DataTable | Select-Object -ExpandProperty Name

				$Databases = $Databases.where({$_.Name -in $PreferredReplicas})
			}

			if ($BackupType -eq 'log') {
				$Databases = $Databases.where({$_.RecoveryModel -ne 'Simple'})

				if ($PSCmdlet.ParameterSetName -notIn @('TailLog-ServerInstance', 'TailLog-SmoServerObject')) {
					$DataTable = ($SmoServerObject.Databases['msdb'].ExecuteWithResults($Query_LogShippingPrimary)).Tables[0]

					if ($DataTable.Rows.Count -gt 0) {
						[string[]]$LogShippingPrimary = $DataTable | Select-Object -ExpandProperty Name

						$Databases = $Databases.where({$_.Name -NotIn $LogShippingPrimary})
					}
				}
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform $BackupType backup on database ""$Item"".  Database does not exist or database not eligible for $BackupType backup on SQL server instance $ServerInstance."
				}
			}

			[scriptblock]$RecoveryStatusScriptBlock = {
				param(
					$DatabaseObject,
					$Query_DatabaseRecoveryStatus
				)
				($DatabaseObject.ExecuteWithResults($Query_DatabaseRecoveryStatus)).Tables
			}

			$RecoveryStatusDataTable = Invoke-RetryScriptBlock -ScriptBlock $RecoveryStatusScriptBlock -Arguments @($SmoServerObject.Databases['master'], $Query_DatabaseRecoveryStatus)

			:DatabaseLoop foreach ($Database in $Databases) {
				Write-Verbose "$($Database.Name)"

				try {
					if ($SmoServerObject.IsHadrEnabled -and [string]::IsNullOrEmpty($Database.AvailabilityGroupName)) {
						$BackupChildPath = Invoke-ReplaceInvalidCharacter -InputString $([string]::Format('{0}.{1}', $Database.Name, $SmoServerObject.NetName))
					} else {
						$BackupChildPath = Invoke-ReplaceInvalidCharacter -InputString $Database.name
					}

					$DatabaseBackupPath = Join-Path2 -Path $BackupPath -ChildPath $BackupChildPath

					if ($PSCmdlet.ShouldProcess($DatabaseBackupPath, 'Create folder')) {
						[void][System.IO.Directory]::CreateDirectory($DatabaseBackupPath)
					}

					$BackupTimestamp = $([DateTime]::Now).ToUniversalTime().ToString('yyyyMMddHHmmss')

					$BackupParameters = @{
						'DatabaseObject' = $Database
						'MediaDescription' = "$($Database.Name) Backup"
						'BackupSetName' = [string]::Format('{0} {1}', $Database.Name, $BackupTimestamp)
						'Checksum' = $true
						'BackupCompression' = 'Default'
						'RetainDays' = $RetainDays
						'MaxTransferSize' = 128KB
						'Debug' = $false
					}

					if ($Database.Name.Length -gt 113) {
						$BackupParameters.BackupSetName = [string]::Format('{0} {1}', $Database.Name.SubString(0, 113), $BackupTimestamp)
					}

					$DatabaseRecoveryStatus = $RecoveryStatusDataTable.Select("database_id = $($Database.ID) and database_guid = '$($Database.DatabaseGuid)'")

					switch ($BackupType) {
						'Full' {
							[BackupType]$EffectiveBackupType = 'Full'

							if ($CopyOnly) {
								$BackupParameters.Add('CopyOnly', $true)
							}
						}
						'Diff' {
							if ($DatabaseRecoveryStatus.Count -eq 0 -or $DatabaseRecoveryStatus.IsReplaced -eq 1) {
								Write-Warning 'Full backup required before Diff backup can be performed.  A full backup will be performed.'

								[BackupType]$EffectiveBackupType = 'Full'
							} elseif ($Database.ReadOnly) {
								Write-Warning 'Database is read-only. Differential will not be performed.'

								continue DatabaseLoop
							} else {
								$ModifiedDataTable = $($Database.ExecuteWithResults($Query_Modified)).Tables[0]

								if ($DatabaseRecoveryStatus.backup_set_id -is [System.DBNull] -or $ModifiedDataTable.ModifiedPercent -gt $DiffBackupThreshold -or $Database.LastBackupDate -eq '0001-01-01 00:00:00' -or $Database.Name -eq 'master') {
									[BackupType]$EffectiveBackupType = 'Full'
								} else {
									if ($SmoServerObject.IsHadrEnabled -and $Database.Name -in $SmoServerObject.AvailabilityGroups.AvailabilityDatabases.Name) {
										if ($($Database.ExecuteWithResults([string]::Format($Query_DifferentialBaseTime, $Database.CreateDate))).Tables[0].Rows.Count -gt 0) {
											Write-Warning 'Full backup required before differential backup can be performed.  A full backup will be performed.'

											[BackupType]$EffectiveBackupType = 'Full'
										} else {
											 [BackupType]$EffectiveBackupType = 'Diff'
										}
									} else {
										[BackupType]$EffectiveBackupType = 'Diff'
									}
								}

								if ($EffectiveBackupType -eq 'Diff') {
									if ($ModifiedDataTable.ModifiedSizeMB -gt 1048576) {
										$BackupFileCount = 8
									} elseif ($ModifiedDataTable.ModifiedSizeMB -gt 524288) {
										$BackupFileCount = 4
									} elseif ($ModifiedDataTable.ModifiedSizeMB -gt 262144) {
										$BackupFileCount = 2
									} else {
										$BackupFileCount = 1
									}
								}
							}
						}
						'Log' {
							if ($DatabaseRecoveryStatus.Count -eq 0 -or $DatabaseRecoveryStatus.IsReplaced -eq 1) {
								if ($TailLog) {
									throw [System.Management.Automation.ErrorRecord]::New(
										[Exception]::New('Tail log backup cannot be performed without a full backup of database.'),
										'1',
										[System.Management.Automation.ErrorCategory]::InvalidOperation,
										$Database
									)
								} elseif ($Database.ReadOnly) {
									throw [System.Management.Automation.ErrorRecord]::New(
										[Exception]::New("Readonly Database in $($Database.RecoveryModel) recovery model.  Transaction log cannot be backed up within a readonly database.  Readonly databases should be in simple recovery model"),
										'1',
										[System.Management.Automation.ErrorCategory]::InvalidOperation,
										$Database
									)
								}

								Write-Warning 'Full backup required before log backup can be performed.  A full backup will be performed.'

								[BackupType]$EffectiveBackupType = 'Full'
							} elseif ($DatabaseRecoveryStatus.last_log_backup_lsn -is [System.DBNull] -or $DatabaseRecoveryStatus.backup_set_id -is [System.DBNull]) {
								if ($TailLog) {
									throw [System.Management.Automation.ErrorRecord]::New(
										[Exception]::New('Tail log backup cannot be performed without a full backup of database.'),
										'1',
										[System.Management.Automation.ErrorCategory]::InvalidOperation,
										$Database
									)
								} elseif ($Database.ReadOnly) {
									throw [System.Management.Automation.ErrorRecord]::New(
										[Exception]::New("Readonly Database in $($Database.RecoveryModel) recovery model.  Transaction log cannot be backed up within a readonly database.  Readonly databases should be in simple recovery model"),
										'1',
										[System.Management.Automation.ErrorCategory]::InvalidOperation,
										$Database
									)
								}

								if ($SmoServerObject.IsHadrEnabled -and $Database.Name -in $SmoServerObject.AvailabilityGroups.AvailabilityDatabases.Name) {
									if ($($Database.ExecuteWithResults([string]::Format($Query_DifferentialBaseTime, $Database.CreateDate))).Tables[0].Rows.Count -gt 0) {
										Write-Warning 'Full backup required before transaction log backup can be performed.  A full backup will be performed.'

										[BackupType]$EffectiveBackupType = 'Full'
									} elseif ($Database.LastBackupDate -eq '0001-01-01 00:00:00') {
										Write-Warning 'Backup chain has been broken.  A full backup will be performed.'

										[BackupType]$EffectiveBackupType = 'Full'
									} else {
										[BackupType]$EffectiveBackupType = 'Log'
									}
								} else {
									if ($Database.LastBackupDate -eq '0001-01-01 00:00:00') {
										Write-Warning 'Backup chain has been broken.  A full backup will be performed.'

										[BackupType]$EffectiveBackupType = 'Full'
									} else {
										[BackupType]$EffectiveBackupType = 'Log'
									}
								}
							} else {
								[BackupType]$EffectiveBackupType = 'Log'
							}

							if ($EffectiveBackupType -eq 'Log') {
								$BackupFileCount = 1
							}
						}
					}

					if ($EffectiveBackupType -in @('Diff', 'Full')) {
						if ($Database.RecoveryModel -in @('Full', 'BulkLogged')) {
							$BackupParameters.Add('FileGroup', $Database.FileGroups.Name)
						}
					}

					if ($EffectiveBackupType -eq 'Full') {
						$TotalDataSizeKB = 0

						foreach ($FileGroup in $Database.FileGroups) {
							foreach ($File in $FileGroup.Files) {
								$TotalDataSizeKB += $File.Size
							}
						}

						if ($TotalDataSizeKB / 1024 -gt 1048576) {
							$BackupFileCount = 8
						} elseif ($TotalDataSizeKB / 1024 -gt 524288) {
							$BackupFileCount = 4
						} elseif ($TotalDataSizeKB / 1024 -gt 262144) {
							$BackupFileCount = 2
						} else {
							$BackupFileCount = 1
						}
					}

					$BackupFileBaseName = Invoke-ReplaceInvalidCharacter -InputString $([string]::Format('{0}_{1}', $Database.Name, $BackupTimestamp))

					if ($(Join-Path2 -Path $DatabaseBackupPath -ChildPath "$BackupFileBaseName.xx.xxx").Length -gt 259) {
						$AdjustedLength = 259 - ($DatabaseBackupPath.Length + 20)

						if ($AdjustedLength -lt 0) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('The length of the backup device name provided exceeds supported limit of 259 characters.'),
								'1',
								[System.Management.Automation.ErrorCategory]::LimitsExceeded,
								$DatabaseBackupPath
							)
						}

						$BackupFileBaseName = Invoke-ReplaceInvalidCharacter -InputString $([string]::Format('{0}_{1}', $Database.Name.SubString(0, $AdjustedLength), $BackupTimestamp))
					}

					switch ($EffectiveBackupType) {
						'Full' {
							$BackupFileExtension = '.bak'

							if ($Database.RecoveryModel -eq 'Simple') {
								$BackupParameters.Add('BackupType', 'Database')
							} else {
								$BackupParameters.Add('BackupType', 'FileOrFileGroup')
							}

							$BackupParameters.Add('MediaName', "$($BackupFileBaseName).bak")
							$BackupParameters.Add('BackupSetDescription', "Full backup of $($Database.Name)")
						}
						'Diff' {
							$BackupFileExtension = '.dif'

							if ($Database.RecoveryModel -eq 'Simple') {
								$BackupParameters.Add('BackupType', 'Differential')
							} else {
								$BackupParameters.Add('BackupType', 'FileOrFileGroupDifferential')
							}

							$BackupParameters.Add('MediaName', "$($BackupFileBaseName).dif")
							$BackupParameters.Add('BackupSetDescription', "Differential backup of $($Database.Name)")
						}
						'Log' {
							$BackupFileExtension = '.trn'

							$BackupParameters.Add('BackupType', 'Log')
							$BackupParameters.Add('MediaName', "$($BackupFileBaseName).trn")
							$BackupParameters.Add('BackupSetDescription', "Log backup of $($Database.Name)")
							$BackupParameters.Add('TailLog', $TailLog)
						}
					}

					if ($BackupFileCount -eq 1) {
						$BackupParameters.Add('BackupFile', $(Join-Path2 -Path $DatabaseBackupPath -ChildPath $([string]::Format('{0}{1}', $BackupFileBaseName, $BackupFileExtension))))
					} else {
						$BackupFileList = [System.Collections.Generic.List[string]]::New()

						for ($i = 0; $i -lt $BackupFileCount; $i++) {
							$BackupFileList.Add($(Join-Path2 -Path $DatabaseBackupPath -ChildPath $([string]::Format('{0}.{1}{2}', $BackupFileBaseName, $($i + 1).ToString('00') , $BackupFileExtension))))
						}

						$BackupParameters.Add('BackupFile', $BackupFileList.ToArray())
					}

					switch ($SmoServerObject.VersionMajor) {
						{$PSItem -ge 13} {
							$Database.ExecuteNonQuery('EXEC sp_flush_log;')

							if ($Database.Name -ne 'master') {
								if ($Database.QueryStoreOptions.ActualState -ne 'Off' ) {
									$Database.ExecuteNonQuery('EXEC sp_query_store_flush_db;')
								}
							}
						}
						{$PSItem -ge 14} {
							#2017
						}
						{$PSItem -ge 15} {
							#2019
						}
						{$PSItem -ge 16} {
							#2022
						}
						{$PSItem -ge 17} {
							#2025
						}
						Default {
							$PSCmdlet.WriteError(
								[System.Management.Automation.ErrorRecord]::New(
									[Exception]::New('Unrecognized SQL Server version.'),
									'1',
									[System.Management.Automation.ErrorCategory]::NotImplemented,
									$PSItem
								)
							)
						}
					}

					if ($PSCmdlet.ShouldProcess($Database.Name, "$($BackupParameters.BackupType) Backup of database")) {
						if ($TailLog) {
							$SmoServerObject.KillAllProcesses($Database.Name)
						}

						$Result = Backup-SmoDatabase @BackupParameters

						$Backup = [SqlServerMaintenance.Backup]::New()

						$Backup.DatabaseName = $Database.Name
						$Backup.BackupType = $BackupParameters.BackupType
						$Backup.Pages = $Result.Pages
						$Backup.Seconds = $Result.Seconds
						$Backup.MBPerSecond = $Result.MBPerSecond

						if ($MaintenanceDatabaseStatus.AdminDatabase) {
							$FormatStringArray = @(
								$StatisticsSchemaName,
								$StatisticsTableName,
								$Backup.DatabaseName.Replace("'", "''"),
								$Database.DatabaseGuid
								$BackupParameters.MediaName.Replace("'", "''"),
								$EffectiveBackupType
								$Backup.Pages,
								$Backup.Seconds,
								$Backup.MBPerSecond
							)

							$NonQueryString = [string]::Format($Query_BackupStatistics, $FormatStringArray)

							$SmoServerObject.Databases[$StatisticsDatabaseName].ExecuteNonQuery($NonQueryString)
						}

						$Backup
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Backup Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}

					Start-Sleep -Seconds 5
				}
			}

			if (-not $PSBoundParameters.ContainsKey('DatabaseName')) {
				Remove-SqlBackupFile -BackupPath $BackupPath -RetainDays $RetainDays -Force
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Backup Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceCheckDb {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType(
		[SqlServerMaintenance.CheckDb],
		[SqlServerMaintenance.CheckDbResult]
	)]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, 4096)]
		[int]$MaxDOP,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$PhysicalOnlyThreshold = 51200,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$NoIndex,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$EstimateOnly,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$IncludeInfoMessage
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.CheckDb.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Integrity Check Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		if ($Script:OutputMethod -ne 'ConsoleHost') {
			if ($EstimateOnly) {
				Write-Warning 'EstimateOnly is not supported in non-interactive sessions.  EstimateOnly is ignored.'
			}

			if ($IncludeInfoMessage) {
				Write-Warning 'IncludeInfoMessage is not supported in non-interactive sessions.  IncludeInfoMessage is ignored.'
			}
		}

		$Query_CheckDbStatistics = "INSERT INTO [{0}].[{1}] (CollectionDate, DatabaseName, DatabaseGUID, IsNoIndex, CheckDbOptions, Status)
			VALUES (SYSDATETIMEOFFSET(), N'{2}', CAST('{3}' AS UNIQUEIDENTIFIER), {4}, '{5}', '{6}');"
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform database integrity check database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Checking database $($Database.Name)."

				try {
					if ($SmoServerObject.ConnectionContext.SqlConnectionObject.State -ne 'Open') {
						$SmoServerObject.ConnectionContext.SqlConnectionObject.Open()
					}

					$RowsFileGroups = $Database.FileGroups.where({$_.FileGroupType -eq 'RowsFileGroup'})

					$DataSpaceUsedMB = $($RowsFileGroups.Files | Measure-Object -Sum UsedSpace).Sum / 1024

					$CheckDBOptionsList = [System.Collections.Generic.List[string]]::New()

					if ($NoIndex) {
						$CheckDBArgument = '0, NOINDEX'
					} else {
						$CheckDBArgument = '0'
					}

					$CheckDBOptionsList.AddRange([string[]]@('TABLERESULTS', 'ALL_ERRORMSGS'))

					if ($Script:OutputMethod -eq 'ConsoleHost') {
						if (-not $IncludeInfoMessage) {
							$CheckDBOptionsList.Add('NO_INFOMSGS')
						}
					} else {
						$CheckDBOptionsList.Add('NO_INFOMSGS')
					}

					if ($DataSpaceUsedMB -gt $PhysicalOnlyThreshold) {
						$CheckDBOptionsList.Add('PHYSICAL_ONLY')
					} else {
						if (-not $NoIndex) {
							$CheckDBOptionsList.Add('EXTENDED_LOGICAL_CHECKS')
						}

						$CheckDBOptionsList.Add('DATA_PURITY')
					}

					if ($PSBoundParameters.ContainsKey('MaxDOP')) {
						$CheckDBOptionsList.Add([string]::Format('MAXDOP = {0}', $MaxDOP))
					}

					if ($EstimateOnly) {
						$CheckDBOptionsList.Add('ESTIMATEONLY')
					}

					$CheckDBOptions = [String]::Join(', ', $CheckDBOptionsList)

					$QueryString = [string]::Format('DBCC CHECKDB({0}) WITH {1};', $CheckDBArgument, $CheckDBOptions)

					$SQLCommand = [Microsoft.Data.SqlClient.SqlCommand]::New()
					$SQLCommand.Connection = $SmoServerObject.ConnectionContext.SqlConnectionObject
					$SQLCommand.CommandTimeout = 0
					$SQLCommand.CommandText = $QueryString
					$SQLCommand.Connection.ChangeDatabase($Database.Name)

					$CheckDbStatus = $null

					$Dataset = [System.Data.DataSet]::New()

					if ($PSCmdlet.ShouldProcess($Database.Name, 'Perform CheckDB')) {
						$SqlDataReader = $SQLCommand.ExecuteReader()

						try {
							$Dataset.Load($SqlDataReader, [System.Data.LoadOption]::PreserveChanges, 'CheckDb')
						}
						catch {
							$PSCmdlet.WriteError($_)
						}

						$SqlDataReader.Dispose()

						$SQLCommand.Dispose()

						if ($DataSet.Tables['CheckDb'].Rows.Count -eq 0) {
							$CheckDbStatus = 'S'
						} else {
							$DataView = [System.Data.DataView]::New($DataSet.Tables['CheckDb'])

							$DataView.RowFilter = 'Level > 10'

							if ($DataView.Count -eq 0) {
								$CheckDbStatus = 'S'
							} else {
								$CheckDbStatus = 'F'
							}
						}
					}

					if ($MaintenanceDatabaseStatus.AdminDatabase) {
						$FormatStringArray = @(
							$StatisticsSchemaName,
							$StatisticsTableName,
							$Database.Name,
							$Database.DatabaseGuid,
							[int]$($NoIndex -eq $true),
							$CheckDBOptions,
							$CheckDbStatus
						)

						$NonQueryString = [string]::Format($Query_CheckDbStatistics, $FormatStringArray)

						if ($PSCmdlet.ShouldProcess($MaintenanceDatabaseStatus.AdminDatabase, 'Record CheckDB Results')) {
							$SmoServerObject.Databases[$StatisticsDatabaseName].ExecuteNonQuery($NonQueryString)
						}
					}

					if ($DataSet.Tables['CheckDb'] -is [System.Data.DataTable] -and $DataSet.Tables['CheckDb'].Rows.Count -gt 0) {
						if ($CheckDbStatus -eq 'F') {
							$PSCmdlet.WriteError(
								[System.Management.Automation.ErrorRecord]::New(
									[Exception]::New('Integrity Errors found in database.'),
									'1',
									[System.Management.Automation.ErrorCategory]::InvalidResult,
									$Database.Name
								)
							)
						}

						switch ($Script:OutputMethod) {
							'ConsoleHost' {
								foreach ($Row in $DataSet.Tables['CheckDb'].Rows) {
									$Output = [SqlServerMaintenance.CheckDb]::New()

									$Output.DatabaseName = $Database.Name

									foreach ($ColumnName in $DataSet.Tables['CheckDb'].Columns.ColumnName) {
										if ($Row.$ColumnName -isnot [System.DBNull]) {
											$Output.$ColumnName = $Row.$ColumnName
										}
									}

									$Output
								}
							}
							Default {
								$Result = [SqlServerMaintenance.CheckDbResult]::New()

								$Result.DatabaseName = $Database.Name
								$Result.IsNoIndex = $NoIndex
								$Result.CheckDBOptions = $CheckDBOptionsList
								$Result.CheckDbStatus = $CheckDbStatus

								$Result

								$RecordXml = ConvertTo-RecordXML -InputObject $Dataset

								$SummaryItem = [ordered]@{
									'SqlInstance' = $SmoServerObject.Name
									'DatabaseName' = $Database.Name
								}

								$EmailBody = Build-MailBody -Xml $RecordXml -SummaryItem $SummaryItem

								$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

								$MailMessageParameters.Add('Subject', 'SQL Integrity Check Failure')
								$MailMessageParameters.Add('Body', $EmailBody)

								Send-MailToolMessage @MailMessageParameters
							}
						}
					} else {
						if ($Script:OutputMethod -ne 'ConsoleHost') {
							$Result = [SqlServerMaintenance.CheckDbResult]::New()

							$Result.DatabaseName = $Database.Name
							$Result.IsNoIndex = $NoIndex
							$Result.CheckDBOptions = $CheckDBOptionsList
							$Result.CheckDbStatus = $CheckDbStatus

							$Result
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Integrity Check Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
				finally {
					if (Test-Path -Path Variable:\DataSet) {
						$DataSet.Dispose()
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Integrity Check Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceColumnStoreMaintenance {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.Index])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$DeletedRowsPercent = 10,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$RowGroupQuality = 500000,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$PercentageRowGroupQuality = 20
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.ColumnStore.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Column Store Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryString = 'WITH cs AS (
			SELECT rg.object_id
			,	rg.index_id
			,	rg.partition_number
			,	CountRGs = COUNT(*)
			,	TotalRows = SUM(rg.total_rows)
			,	TotalRowsSegmented = SUM(rg.total_rows) * 1.0 / 1048576
			,	AvgRowsPerRG = AVG(rg.total_rows)
			,	CountRGLessThanQualityMeasure = SUM(CASE WHEN rg.Total_Rows < ' + $RowGroupQuality + ' THEN 1 ELSE 0 END)
			,	PercentageRGLessThanQualityMeasure = CAST((SUM(CASE WHEN rg.Total_Rows < ' + $RowGroupQuality + " THEN 1.0 ELSE 0 END) / COUNT(*) * 100) AS decimal(5,2))
			,	DeletedRowsPercent = SUM(rg.deleted_rows * 1.0) / SUM(rg.total_rows * 1.0) * 100
			,	NumRowgroupsWithDeletedRows = SUM(CASE WHEN rg.deleted_rows > 0 THEN 1 ELSE 0 END)
			FROM sys.column_store_row_groups rg
			WHERE rg.state = 3
			GROUP BY rg.object_id
			,	rg.partition_number
			,	rg.index_id
		),
		csd AS (
			SELECT MaxDictionarySize = MAX(d.on_disk_size)
			,	MaxDictionaryEntryCount = MAX(d.entry_count)
			,	MaxPartitionNumber = MAX(p.partition_number)
			,	p.object_id
			,	p.partition_number
			FROM sys.column_store_dictionaries d
			INNER JOIN sys.partitions p ON d.hobt_id = p.hobt_id
			GROUP BY p.object_id
			,	p.partition_number
		)
		SELECT CollectionDate = SYSDATETIMEOFFSET()
		,	DatabaseName = DB_NAME()
		,	SchemaName = s.name
		,	ObjectID = cs.object_id
		,	ObjectName = o.name
		,	IndexID = cs.index_id
		,	IndexName = i.name
		,	IndexType = i.type_desc
		,	PartitionNumber = cs.partition_number
		,	cs.CountRGs
		,	cs.TotalRows
		,	cs.AvgRowsPerRG
		,	cs.CountRGLessThanQualityMeasure
		,	cs.PercentageRGLessThanQualityMeasure
		,	cs.DeletedRowsPercent
		,	cs.NumRowgroupsWithDeletedRows
		,	csd.MaxDictionarySize
		,	csd.MaxDictionaryEntryCount
		,	csd.MaxPartitionNumber
		,	MaxDOP = (
				SELECT CASE WHEN cs.TotalRowsSegmented < 1.0 THEN 1
					WHEN cs.TotalRowsSegmented < effective_max_dop THEN FLOOR(cs.TotalRowsSegmented)
					ELSE 0 END
				FROM sys.dm_resource_governor_workload_groups
				WHERE group_id IN (SELECT group_id FROM sys.dm_exec_requests WHERE session_id = @@spid)
			)
		FROM sys.objects o
		INNER JOIN sys.schemas s ON o.schema_id = s.schema_id
		INNER JOIN sys.indexes i ON o.object_id = i.object_id
		INNER JOIN sys.partitions p ON o.object_id = p.object_id
			AND i.index_id = p.index_id
		INNER JOIN cs ON o.object_id = cs.object_id
			AND p.index_id = cs.index_id
			AND p.partition_number = cs.partition_number
		INNER JOIN csd ON cs.object_id = csd.object_id
			AND cs.partition_number = csd.partition_number
		WHERE i.type_desc IN ('CLUSTERED COLUMNSTORE', 'NONCLUSTERED COLUMNSTORE')
		ORDER BY ObjectName
		,	IndexName
		,	PartitionNumber
		OPTION (RECOMPILE);"

		$ResultsColumns = @{
			'CountRGsResult' = 'System.Int32'
			'AvgRowsPerRGResult' = 'System.Decimal'
			'CountRGLessThanQualityMeasureResult' = 'System.Int32'
			'PercentageRGLessThanQualityMeasureResult' = 'System.Decimal'
			'DeletedRowsPercentResult' = 'System.Decimal'
			'NumRowgroupsWithDeletedRowsResult' = 'System.Int32'
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform column store maintenance on database ""$Item"".  Database does not exist or database not eligible for column store maintenance on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Performing column store index maintenance on database $Database."

				try {
					$ColumnStoreStats = $Database.ExecuteWithResults($QueryString)

					if ($ColumnStoreStats.Tables[0].Rows.Count -eq 0) {
						continue
					}

					foreach ($Row in $ColumnStoreStats.Tables[0]) {
						try {
							$IndexOutput = [SqlServerMaintenance.Index]::New()

							$IndexOutput.SqlInstanceName = $SmoServerObject.Name
							$IndexOutput.DatabaseName = $Database.Name
							$IndexOutput.SchemaName = $Row.SchemaName
							$IndexOutput.TableName = $Row.ObjectName
							$IndexOutput.IndexName = $Row.IndexName
							$IndexOutput.PartitionNumber = $Row.PartitionNumber

							if ($Row.DeletedRowsPercent -ge $DeletedRowsPercent -or (
									$Row.AvgRowsPerRG -lt $RowGroupQuality -and
									$Row.TotalRows -gt $RowGroupQuality -and
									$Row.PercentageRGLessThanQualityMeasure -ge $PercentageRowGroupQuality -and
									$Row.MaxDictionarySize -lt 16777216
								)
							) {
								Write-Verbose $([string]::Format('Rebuilding index {0} on {1}.{2}', $Row.IndexName, $Row.SchemaName, $Row.ObjectName))

								$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild

								if ($Row.MaxPartitionNumber -eq 1) {
									$SqlNonQuery = [string]::Format('ALTER INDEX [{0}] ON [{1}].[{2}] REBUILD WITH (MAXDOP = {3});', $Row.IndexName, $Row.SchemaName, $Row.ObjectName, $Row.MaxDOP)
								} else {
									$SqlNonQuery = [string]::Format('ALTER INDEX [{0}] ON [{1}].[{2}] REBUILD PARTITION = {3} WITH (MAXDOP = {4});', $Row.IndexName, $Row.SchemaName, $Row.ObjectName, $Row.PartitionNumber, $Row.MaxDOP)
								}

								if ($PSCmdlet.ShouldProcess($Database.Name, 'Execute column store index rebuild')) {
									$Database.ExecuteNonQuery($SqlNonQuery)
								}
							}

							$IndexOutput
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									throw $ErrorRecord
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
										'TableName' = [string]::Format('[{0}].[{1}]', $Row.SchemaName, $Row.ObjectName)
										'IndexName' = $Row.IndexName
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Index Maintenance Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}

					foreach ($Key in $ResultsColumns.Keys) {
						$DataColumn = [Data.DataColumn]::New()

						$DataColumn.ColumnName = $Key
						$DataColumn.DataType = [System.Type]::GetType($ResultsColumns[$Key])

						$ColumnStoreStats.Tables[0].Columns.Add($DataColumn)

						$DataColumn.Dispose()
					}

					$ColumnStoreStats.Tables[0].Columns.Remove('MaxDictionarySize')
					$ColumnStoreStats.Tables[0].Columns.Remove('MaxDictionaryEntryCount')
					$ColumnStoreStats.Tables[0].Columns.Remove('MaxPartitionNumber')
					$ColumnStoreStats.Tables[0].Columns.Remove('MaxDOP')

					$ColumnStoreStatsResult = $Database.ExecuteWithResults($QueryString)

					foreach ($Row in $ColumnStoreStatsResult.Tables[0]) {
						$ColumnStoreStatsRow = $ColumnStoreStats.Tables[0].where({$_.ObjectID -eq $Row.ObjectID -and $_.IndexID -eq $Row.IndexID -and $_.PartitionNumber -eq $Row.PartitionNumber})

						if ($ColumnStoreStatsRow.Count -gt 0) {
							$ColumnStoreStatsRow[0].CountRGsResult = $Row.CountRGs
							$ColumnStoreStatsRow[0].AvgRowsPerRGResult = $Row.AvgRowsPerRG
							$ColumnStoreStatsRow[0].CountRGLessThanQualityMeasureResult = $Row.CountRGLessThanQualityMeasure
							$ColumnStoreStatsRow[0].PercentageRGLessThanQualityMeasureResult = $Row.PercentageRGLessThanQualityMeasure
							$ColumnStoreStatsRow[0].DeletedRowsPercentResult = $Row.DeletedRowsPercent
							$ColumnStoreStatsRow[0].NumRowgroupsWithDeletedRowsResult = $Row.NumRowgroupsWithDeletedRows
						}
					}

					if ($MaintenanceDatabaseStatus.AdminDatabase) {
						if ($PSCmdlet.ShouldProcess($Database.Name, 'Bulk Copy index results')) {
							$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

							$SqlClientBulkCopyParameters = @{
								'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
								'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTableName)
								'DataTable' = $ColumnStoreStats.Tables[0]
							}

							Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Column Store Index Maintenance Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Column Store Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceCycleErrorLog {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$JobServer = $SmoServerObject.JobServer
			$DatabaseObject = $SmoServerObject.Databases['master']
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Column Store Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}
	}

	process {
		try {
			if ($PSCmdlet.ShouldProcess('ErrorLog', 'Recycle')) {
				[void]$DatabaseObject.ExecuteNonQuery('EXECUTE sp_cycle_errorlog;')
			}

			[int]$i = 0

			while ($JobServer.Jobs.where({$_.CurrentRunStatus -eq 'Executing' -and $_.JobSteps.SubSystem -eq 'CmdExec'}).Count -gt 0) {
				if ($i -gt 600) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Unable to recycle SQL Server Agent log due to CmdExec job running.'),
						'1',
						[System.Management.Automation.ErrorCategory]::OperationTimeout,
						$JobServer
					)
				}

				Start-Sleep -Seconds 5

				$i += 5
			}

			if ($PSCmdlet.ShouldProcess('Agent ErrorLog', 'Recycle')) {
				[void]$DatabaseObject.ExecuteNonQuery('EXECUTE msdb.dbo.sp_cycle_agent_errorlog;')
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Error Log Recycle Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceFullTextIndexMaintenance {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.FullTextIndex])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$IndexSizeThreshold = 1,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$FragmentationThreshold = 10,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$FragmentSizeThreshold = 50,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$FragmentCountThreshold = 30
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			if ($SmoServerObject.IsFullTextInstalled -eq $false) {
				Write-Warning 'Full-Text is not installed.'

				return
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTable = $Script:PSMConfig.Config.AdminDatabase.Statistics.FullTextIndex.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord =  $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Full Text Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryString = "WITH f AS (
			SELECT
				table_id
			,	COUNT(*) AS FragmentsCount
			,	CAST(SUM(data_size / (1024. * 1024.)) AS decimal(9,2)) AS IndexSizeMb
			,	CAST(MAX(data_size / (1024. * 1024.)) AS decimal(9,2)) AS LargestFragmentMb
			FROM sys.fulltext_index_fragments
			WHERE status = 4
				OR status = 6
			GROUP BY table_id
		)
		SELECT SYSDATETIMEOFFSET() AS CollectionDate
		,	DB_NAME() AS DatabaseName
		,	s.name AS SchemaName
		,	fi.object_id AS ObjectID
		,	t.name AS ObjectName
		,	c.fulltext_catalog_id AS CatalogId
		,	c.[name] AS CatalogName
		,	fi.unique_index_id AS UniqueIndexID
		,	f.IndexSizeMb
		,	f.FragmentsCount
		,	f.LargestFragmentMb
		,	f.IndexSizeMb - f.LargestFragmentMb AS IndexFragmentationSpaceMb
		,	CASE WHEN f.IndexSizeMb = 0 THEN 0.0
				ELSE 100.0 * (f.IndexSizeMb - f.LargestFragmentMb) / f.IndexSizeMb END AS IndexFragmentationPct
		FROM sys.tables t
		INNER JOIN sys.schemas s ON t.schema_id = s.schema_id
		INNER JOIN sys.fulltext_indexes fi ON t.[object_id] = fi.[object_id]
		INNER JOIN sys.fulltext_catalogs c ON fi.fulltext_catalog_id = c.fulltext_catalog_id
		INNER JOIN f ON fi.object_id = f.table_id
		WHERE f.IndexSizeMb > $IndexSizeThreshold
		ORDER BY SchemaName
		,	ObjectName
		,	CatalogName;"

		$ResultsColumns = @{
			'IndexSizeMbResult' = 'System.Decimal'
			'FragmentsCountResult' = 'System.Int32'
			'LargestFragmentMbResult' = 'System.Decimal'
			'IndexFragmentationSpaceMbResult' = 'System.Decimal'
			'IndexFragmentationPctResult' = 'System.Decimal'
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.FullTextCatalogs.Count -gt 0 -and $_.name -NotIn @('master', 'tempdb', 'model')})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform index maintenance on database ""$Item"".  Database does not exist or database not eligible for index maintenance on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Performing full text index maintenance on database $($Database.Name)."

				try {
					$FullTextIndexStats = $Database.ExecuteWithResults($QueryString)

					if ($FullTextIndexStats.Tables[0].Rows.Count -eq 0) {
						continue
					}

					$RebuiltFullTextCatalogs = [System.Collections.Generic.HashSet[string]]::New()

					foreach ($Row in $FullTextIndexStats.Tables[0]) {
						try {
							$IndexOutput = [SqlServerMaintenance.FullTextIndex]::New()

							$IndexOutput.SqlInstanceName = $SmoServerObject.Name
							$IndexOutput.DatabaseName = $Database.Name
							$IndexOutput.SchemaName = $Row.SchemaName
							$IndexOutput.TableName = $Row.ObjectName
							$IndexOutput.CatalogName = $Row.CatalogName

							if (-not $RebuiltFullTextCatalogs.Contains($Row.CatalogName)) {
								if ($Row.IndexFragmentationPct -gt $FragmentationThreshold -or $Row.IndexFragmentationSpaceMb -gt $FragmentSizeThreshold -or $Row.FragmentsCount -gt $FragmentCountThreshold) {
									Write-Verbose $([string]::Format('Rebuilding full text catalog {0}.', $Row.CatalogName))

									$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild

									$SqlNonQuery = [string]::Format('ALTER FULLTEXT CATALOG [{0}] REBUILD', $Row.CatalogName)

									if ($PSCmdlet.ShouldProcess($Row.CatalogName, 'Rebuild full text catalog')) {
										$Database.ExecuteNonQuery($SqlNonQuery)
									}

									[void]$RebuiltFullTextCatalogs.Add($Row.CatalogName)
								}
							}

							$IndexOutput
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									throw $ErrorRecord
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
										'FullTextCatalog' = $Row.CatalogName
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Full Text Index Maintenance Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}

					foreach ($Key in $ResultsColumns.Keys) {
						$DataColumn = [Data.DataColumn]::New()

						$DataColumn.ColumnName = $Key
						$DataColumn.DataType = [System.Type]::GetType($ResultsColumns[$Key])

						$FullTextIndexStats.Tables[0].Columns.Add($DataColumn)

						$DataColumn.Dispose()
					}

					$FullTextIndexStatsResult = $Database.ExecuteWithResults($QueryString)

					foreach ($Row in $FullTextIndexStatsResult.Tables[0]) {
						$FullTextIndexStatsRow = $FullTextIndexStats.Tables[0].where({$_.ObjectID -eq $Row.ObjectID -and $_.CatalogName -eq $Row.CatalogName -and $_.UniqueIndexID -eq $Row.UniqueIndexID})

						if ($FullTextIndexStatsRow.Count -gt 0) {
							$FullTextIndexStatsRow[0].IndexSizeMbResult = $Row.IndexSizeMb
							$FullTextIndexStatsRow[0].FragmentsCountResult = $Row.FragmentsCount
							$FullTextIndexStatsRow[0].LargestFragmentMbResult = $Row.LargestFragmentMb
							$FullTextIndexStatsRow[0].IndexFragmentationSpaceMbResult = $Row.IndexFragmentationSpaceMb
							$FullTextIndexStatsRow[0].IndexFragmentationPctResult = $Row.IndexFragmentationPct
						}
					}

					if ($MaintenanceDatabaseStatus.AdminDatabase) {
						if ($PSCmdlet.ShouldProcess($Database.Name, 'Bulk Copy index results')) {
							$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

							$SqlClientBulkCopyParameters = @{
								'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
								'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTable)
								'DataTable' = $FullTextIndexStats.Tables[0]
							}

							Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Full Text Index Maintenance Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Full Text Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceIndexMaintenance {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.Index])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$RowCountThreshold = 8192,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[IndexEvalMethod]$IndexEvalMethod = 'PageSpaceUsed',

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$PageSpaceUsedThreshold = 50,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$ReorganizeThreshold = 30,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 100)]
		[int]$RebuildThreshold = 50,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$Online
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			if ($Online -and $SmoServerObject.EngineEdition -ne 'EnterpriseOrDeveloper') {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New("Online is not supported in $($SmoServerObject.EngineEdition) of SQL Server."),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoServerObject
				)
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.Index.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryStringTemplate = "WITH t AS (
				SELECT IndexType
				,	StatsMode
				FROM (
					VALUES (N'CLUSTERED', N'{0}')
					,	(N'HEAP', N'DETAILED')
					,	(N'NONCLUSTERED', N'{0}')
					,	(N'SPATIAL', N'{0}')
					,	(N'XML', N'{0}')	) n(IndexType, StatsMode)
			)
			, c AS (
				SELECT CollectionDate = SYSDATETIMEOFFSET()
				,	DatabaseName = DB_NAME()
				,	DatabaseID = DB_ID()
				,	SchemaName = s.[name]
				,	ObjectID = o.object_id
				,	ObjectName = o.name
				,	IndexID = i.index_id
				,	IndexName = i.[name]
				,	IndexType = i.[type_desc]
				,	PartitionNumber = p.partition_number
				,	AllowPageLocks = i.[allow_page_locks]
				,	[FillFactor] = i.fill_factor
				,	t.StatsMode
				FROM sys.objects o
				INNER JOIN sys.schemas s ON o.schema_id = s.schema_id
				INNER JOIN sys.indexes i ON o.object_id = i.object_id
				INNER JOIN sys.partitions p ON o.object_id = p.object_id
					AND i.index_id = p.index_id
				INNER JOIN sys.dm_db_partition_stats ps ON p.partition_id = ps.partition_id
				INNER JOIN t ON i.[type_desc] = t.IndexType
				WHERE o.is_ms_shipped = 0
					AND i.is_hypothetical = 0
					AND ps.in_row_data_page_count > {1}
			)
			SELECT CollectionDate
			,	DatabaseName
			,	SchemaName
			,	ObjectID
			,	ObjectName
			,	IndexID
			,	IndexName
			,	IndexType
			,	PartitionNumber
			,	AllowPageLocks
			,	[FillFactor]
			,	PageCount = ips.page_count
			,	AvgFragmentation = ips.[avg_fragmentation_in_percent]
			,	ForwardedRecordCount = ips.forwarded_record_count
			,	AvgPageSpaceUsed = ips.avg_page_space_used_in_percent
			FROM c
			CROSS APPLY sys.dm_db_index_physical_stats(c.DatabaseID, c.ObjectID, c.IndexID, c.PartitionNumber, c.StatsMode) ips
			WHERE ips.alloc_unit_type_desc = N'IN_ROW_DATA'
				AND ips.page_count > {1}
				AND ips.index_level = 0
			ORDER BY SchemaName
			,	ObjectName
			,	IndexID
			,	IndexName
			,	PartitionNumber;"

		switch ($IndexEvalMethod) {
			'Fragmentation' {
				$QueryString = [string]::Format($QueryStringTemplate, 'LIMITED', $RowCountThreshold)
			}
			'PageSpaceUsed' {
				$QueryString = [string]::Format($QueryStringTemplate, 'DETAILED', $RowCountThreshold)
			}
			Default {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Invalid index eval method.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$IndexEvalMethod
				)
			}
		}

		$ResultsColumns = @{
			'AvgFragmentationResult' = 'System.Decimal'
			'ForwardedRecordCountResult' = 'System.Int32'
			'FillFactorResult' = 'System.Int16'
			'PageCountResult' = 'System.Int64'
			'AvgPageSpaceUsedResult' = 'System.Decimal'
		}

		$RebuildIndexTemplate = 'ALTER INDEX [{0}] ON [{1}].[{2}] REBUILD WITH (ONLINE = ON);'
		$RebuildIndexPartitionTemplate = 'ALTER INDEX [{0}] ON [{1}].[{2}] REBUILD PARTITION = {3} WITH (ONLINE = ON);'
		$RebuildTableTemplate = 'ALTER TABLE [{0}].[{1}] REBUILD WITH (ONLINE = ON);'
		$RebuildTablePartitionTemplate = 'ALTER TABLE [{0}].[{1}] REBUILD PARTITION = {2} WITH (ONLINE = ON);'
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform index maintenance on database ""$Item"".  Database does not exist or database not eligible for index maintenance on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Performing index maintenance on database $($Database.Name)."

				try {
					$IndexPhysicalStats = $Database.ExecuteWithResults($QueryString)

					if ($IndexPhysicalStats.Tables[0].Rows.Count -eq 0) {
						continue
					}

					foreach ($Row in $IndexPhysicalStats.Tables[0]) {
						try {
							Write-Verbose $([string]::Format('Optimizing index {0} on {1}.{2}', $Row.IndexName, $Row.SchemaName, $Row.ObjectName))

							$IndexOutput = [SqlServerMaintenance.Index]::New()

							$IndexOutput.SqlInstanceName = $SmoServerObject.Name
							$IndexOutput.DatabaseName = $Database.Name
							$IndexOutput.SchemaName = $Row.SchemaName
							$IndexOutput.TableName = $Row.ObjectName
							$IndexOutput.IndexName = $Row.IndexName
							$IndexOutput.PartitionNumber = $Row.PartitionNumber

							$Table = $Database.Tables[$Row.ObjectName, $Row.SchemaName]

							switch ($Row.IndexType) {
								'Heap' {
									switch ($IndexEvalMethod) {
										'Fragmentation' {
											if ($Row.ForwardedRecordCount -gt 0 -or $Row.AvgFragmentation -gt $RebuildThreshold) {
												$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
											}
										}
										'PageSpaceUsed' {
											if ($Row.ForwardedRecordCount -gt 0) {
												$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
											} else {
												if ($Row.FillFactor -eq 0) {
													if ($Row.AvgPageSpaceUsed -lt $PageSpaceUsedThreshold) {
														$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
													}
												} else {
													if ($Row.AvgPageSpaceUsed -lt $Row.FillFactor * ($PageSpaceUsedThreshold / 100)) {
														$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
													}
												}
											}
										}
										Default {
											throw [System.Management.Automation.ErrorRecord]::New(
												[Exception]::New('Invalid index eval method.'),
												'1',
												[System.Management.Automation.ErrorCategory]::InvalidArgument,
												$IndexEvalMethod
											)
										}
									}

									if ($IndexOutput.Mode -eq 'Rebuild') {
										if ($Table.IsPartitioned) {
											if ($Online -and -not $Table.HasXmlIndex) {
												$SqlNonQuery = $([string]::Format($RebuildTablePartitionTemplate, $Row.SchemaName, $Row.ObjectName, $Row.PartitionNumber))

												$Database.ExecuteNonQuery($SqlNonQuery)
											} else {
												$Table.Rebuild($Row.PartitionNumber)
											}
										} else {
											if ($Online -and -not $Table.HasXmlIndex) {
												$SqlNonQuery = $([string]::Format($RebuildTableTemplate, $Row.SchemaName, $Row.ObjectName))

												$Database.ExecuteNonQuery($SqlNonQuery)
											} else {
												$Table.Rebuild()
											}
										}
									} else {
										Write-Verbose 'No index maintenance performed on heap.'
									}
								}
								Default {
									$Index = $Table.Indexes[$Row.IndexName]

									switch ($IndexEvalMethod) {
										'Fragmentation' {
											switch ($Row.AvgFragmentation) {
												{$_ -gt $RebuildThreshold} {
													$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild

													Break
												}
												{$_ -gt $ReorganizeThreshold} {
													if ($Index.DisallowPageLocks) {
														$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::None
													} else {
														if ($Index.IndexType -eq 'ClusteredIndex') {
															$IndexedColumns = $Table.Columns.where({$_.Name -In $Index.IndexedColumns.Name})

															if ($IndexedColumns.DataType.Name -contains 'uniqueidentifier') {
																if ($Table.Columns.DataType.MaximumLength -contains -1) {
																	$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Reorganize
																} else {
																	$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::None
																}
															} else {
																$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Reorganize
															}
														} else {
															$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Reorganize
														}
													}

													Break
												}
												Default {
													$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::None
												}
											}
										}
										'PageSpaceUsed' {
											if ($Row.FillFactor -eq 0) {
												if ($Row.AvgPageSpaceUsed -lt $PageSpaceUsedThreshold) {
													$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
												}
											} else {
												if ($Row.AvgPageSpaceUsed -lt $Row.FillFactor * ($PageSpaceUsedThreshold / 100)) {
													$IndexOutput.Mode = [SqlServerMaintenance.IndexMode]::Rebuild
												}
											}
										}
										Default {
											throw [System.Management.Automation.ErrorRecord]::New(
												[Exception]::New('Invalid index eval method.'),
												'1',
												[System.Management.Automation.ErrorCategory]::InvalidArgument,
												$IndexEvalMethod
											)
										}
									}

									switch ($IndexOutput.Mode) {
										'Rebuild' {
											if ($PSCmdlet.ShouldProcess($Database.Name, 'Execute index rebuild')) {
												if ($Index.IsPartitioned) {
													if ($Online -and $Index.IsOnlineRebuildSupported) {
														$SqlNonQuery = [string]::Format($RebuildIndexPartitionTemplate, $Row.IndexName, $Row.SchemaName, $Row.ObjectName, $Row.PartitionNumber)

														$Database.ExecuteNonQuery($SqlNonQuery)
													} else {
														if ($SmoServerObject.Version -lt [version]'15.0.0') {
															# Added due to bug in SMO that causes error 'Cannot read property XmlCompression. This property is not available on SQL Server 2017.'
															$SqlNonQuery = [string]::Format('ALTER INDEX [{0}] ON [{1}].[{2}] REBUILD PARTITION = {3};', $Row.IndexName, $Row.SchemaName, $Row.ObjectName, $Row.PartitionNumber)

															$Database.ExecuteNonQuery($SqlNonQuery)
														} else {
															$Index.Rebuild($Row.PartitionNumber)
														}
													}
												} else {
													if ($Online -and $Index.IsOnlineRebuildSupported) {
														$SqlNonQuery = [string]::Format($RebuildIndexTemplate, $Row.IndexName, $Row.SchemaName, $Row.ObjectName)

														$Database.ExecuteNonQuery($SqlNonQuery)
													} else {
														$Index.Rebuild()
													}
												}
											}
										}
										'Reorganize' {
											if ($PSCmdlet.ShouldProcess($Database.Name, 'Execute index reorganize')) {
												if ($Index.IsPartitioned) {
													$Index.Reorganize($Row.PartitionNumber)
												} else {
													$Index.Reorganize()
												}
											}
										}
										Default {
											Write-Verbose 'No index maintenance performed.'
										}
									}
								}
							}

							$IndexOutput
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError($ErrorRecord)
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
										'TableName' = [string]::Format('[{0}].[{1}]', $Row.SchemaName, $Row.ObjectName)
										'IndexName' = $Row.IndexName
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Index Maintenance Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}

					foreach ($Key in $ResultsColumns.Keys) {
						$DataColumn = [Data.DataColumn]::New()

						$DataColumn.ColumnName = $Key
						$DataColumn.DataType = [System.Type]::GetType($ResultsColumns[$Key])

						$IndexPhysicalStats.Tables[0].Columns.Add($DataColumn)

						$DataColumn.Dispose()
					}

					$IndexPhysicalStatsResult = $Database.ExecuteWithResults($QueryString)

					foreach ($Row in $IndexPhysicalStatsResult.Tables[0]) {
						$IndexPhysicalStatsRow = $IndexPhysicalStats.Tables[0].where({$_.ObjectID -eq $Row.ObjectID -and $_.IndexName -eq $Row.IndexName -and $_.PartitionNumber -eq $Row.PartitionNumber})

						if ($IndexPhysicalStatsRow.Count -gt 0) {
							$IndexPhysicalStatsRow[0].AvgFragmentationResult = $Row.AvgFragmentation
							$IndexPhysicalStatsRow[0].ForwardedRecordCountResult = $Row.ForwardedRecordCount
							$IndexPhysicalStatsRow[0].FillFactorResult = $Row.FillFactor
							$IndexPhysicalStatsRow[0].PageCountResult = $Row.PageCount
							$IndexPhysicalStatsRow[0].AvgPageSpaceUsedResult = $Row.AvgPageSpaceUsed
						}
					}

					if ($MaintenanceDatabaseStatus.AdminDatabase) {
						if ($PSCmdlet.ShouldProcess($Database.Name, 'Bulk Copy index results')) {
							$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

							$SqlClientBulkCopyParameters = @{
								'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
								'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTableName)
								'DataTable' = $IndexPhysicalStats.Tables[0]
							}

							Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Index Maintenance Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Index Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Invoke-SqlInstanceStatisticsMaintenance {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'Default-ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.TableStatistics])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Microsoft.SqlServer.Management.Smo.StatisticsScanType]$StatisticsScanType = 'Default',

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-SmoServerObject'
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$RowCountThreshold,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'StaticThreshold-SmoServerObject'
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$ModificationCountThreshold,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, 64)]
		[int]$MaxDop = 0
	)

	DynamicParam {
		$RuntimeDefinedParameterDictionary = [System.Management.Automation.RuntimeDefinedParameterDictionary]::New()

		if ($null -eq $PSBoundParameters['StatisticsScanType']) {
			$StatisticsScanType = 'Default'
		} else {
			$StatisticsScanType = $PSBoundParameters['StatisticsScanType']
		}

		switch ($StatisticsScanType) {
			{$_ -in @('Percent', 'Rows')} {
				$ParameterName = 'StatisticsSample'

				$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

				#Region ParameterSet StatisticsSample-ServerInstance
				$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
				$ParameterAttribute.Mandatory = $true
				$ParameterAttribute.ParameterSetName = 'Default-ServerInstance'

				$AttributeCollection.Add($ParameterAttribute)
				#EndRegion

				#Region ParameterSet StatisticsSample-SmoServerObject
				$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
				$ParameterAttribute.Mandatory = $true
				$ParameterAttribute.ParameterSetName = 'Default-SmoServerObject'

				$AttributeCollection.Add($ParameterAttribute)
				#EndRegion

				#Region Validate Range
				if ($StatisticsScanType -eq 'Percent') {
					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New(1, 100)
				} else {
					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New(1, [int64]::MaxValue)
				}

				$AttributeCollection.Add($ValidateRangeAttribute)
				#EndRegion

				$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [int64], $AttributeCollection)

				$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
			}

			{$_ -in @('FullScan', 'Percent', 'Rows')} {
				$ParameterName = 'Persist'

				$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

				#Region ParameterSet StatisticsSample-ServerInstance
				$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
				$ParameterAttribute.Mandatory = $false
				$ParameterAttribute.ParameterSetName = 'Default-ServerInstance'

				$AttributeCollection.Add($ParameterAttribute)
				#EndRegion

				#Region ParameterSet StatisticsSample-SmoServerObject
				$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
				$ParameterAttribute.Mandatory = $false
				$ParameterAttribute.ParameterSetName = 'Default-SmoServerObject'

				$AttributeCollection.Add($ParameterAttribute)
				#EndRegion

				$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [switch], $AttributeCollection)

				$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
			}

			{$_ -in @('Default', 'Resample')} {
				# No Dynamic Parameters
			}

			Default {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Unknown setting.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$StatisticsScanType
				)
			}
		}

		$RuntimeDefinedParameterDictionary
	}

	begin {
		try {
			$ServerInstanceArray = @('Default-ServerInstance', 'StaticThreshold-ServerInstance', 'StatisticsSample-ServerInstance')
			$DynamicSetArray = @('Default-ServerInstance', 'Default-SmoServerObject', 'StatisticsSample-ServerInstance', 'StatisticsSample-SmoServerObject')
			$StaticSetArray = @('StaticThreshold-ServerInstance', 'StaticThreshold-SmoServerObject', 'SampleStaticThreshold-ServerInstance', 'SampleStaticThreshold-SmoServerObject')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceArray) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			if ($PSBoundParameters.ContainsKey('StatisticsSample')) {
				$StatisticsSample = $PSBoundParameters['StatisticsSample']
			}

			if ($PSCmdlet.ParameterSetName -in $DynamicSetArray) {
				$RowCountThreshold = 1024
				$ModificationCountThreshold = 0
			} else {
				if (-not $PSBoundParameters.ContainsKey('RowCountThreshold')) {
					$RowCountThreshold = 0
				}

				if (-not $PSBoundParameters.ContainsKey('ModificationCountThreshold')) {
					$ModificationCountThreshold = 0
				}
			}

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.TableStatistics.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				Write-Warning 'Maintenance database does not exist.  Statistics will not be saved.'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceArray) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceArray) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Statistics Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryString = "SELECT
				CollectionDate = SYSDATETIMEOFFSET()
			,	DatabaseName = DB_NAME()
			,	SchemaName = ss.[name]
			,	ObjectName = o.[name]
			,	StatisticsName = st.[name]
			,	[RowCount] = sp.[rows]
			,	RowsSampled = sp.rows_sampled
			,	LastUpdated = sp.last_updated
			,	ModificationCount = sp.modification_counter
			,	DynamicThreshold = ROUND(SQRT(sp.[rows] * $RowCountThreshold), 0)
			,	DynamicThresholdPercent = ROUND(SQRT(sp.[rows] * $RowCountThreshold) / sp.[rows] * 100, 0)
			FROM sys.objects o
			INNER JOIN sys.schemas ss ON o.schema_id = ss.schema_id
			INNER JOIN sys.stats st ON st.object_id = o.object_id
			CROSS APPLY sys.dm_db_stats_properties(st.object_id, st.stats_id) sp
			OUTER APPLY (
				SELECT type_desc
				FROM sys.indexes
				WHERE object_id = o.object_id
					AND name = st.[name]
			) i
			WHERE o.is_ms_shipped = 0
				AND (i.type_desc IS NULL OR i.type_desc NOT IN ('CLUSTERED COLUMNSTORE', 'NONCLUSTERED COLUMNSTORE', 'NONCLUSTERED HASH'))
			ORDER BY ss.[name]
			,	o.[name]
			,	st.[name];"

		$ResultsColumns = @{
			'RowCountResult' = 'System.Int64'
			'RowsSampledResult' = 'System.Int64'
			'LastUpdatedResult' = 'System.DateTime'
			'ModificationCountResult' = 'System.Int64'
		}

		$StatisticsOptionsList = [System.Collections.Generic.List[string]]::New()

		switch ($StatisticsScanType) {
			'Default' {
				#Nothing
			}
			'FullScan' {
				$StatisticsOptionsList.Add('FULLSCAN')
			}
			'Percent' {
				$StatisticsOptionsList.Add("SAMPLE $StatisticsSample PERCENT")
			}
			'Rows' {
				$StatisticsOptionsList.Add("SAMPLE $StatisticsSample ROWS")
			}
			'Resample' {
				$StatisticsOptionsList.Add('RESAMPLE')
			}
			Default {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Invalid statistics scan type.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$StatisticsScanType
				)
			}
		}

		if ($PSBoundParameters.ContainsKey('MaxDop')) {
			$StatisticsOptionsList.Add("MAXDOP=$MaxDop")
		}

		if ($PSBoundParameters.ContainsKey('Persist')) {
			if ($Persist) {
				$StatisticsOptionsList.Add('PERSIST_SAMPLE_PERCENT=ON')
			} else {
				$StatisticsOptionsList.Add('PERSIST_SAMPLE_PERCENT=OFF')
			}
		}

		$StatisticsOptions = [String]::Join(', ', $StatisticsOptionsList)
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb'})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to perform statistics maintenance on database ""$Item"".  Database does not exist or database not eligible statistics maintenance on SQL server instance $ServerInstance."
				}
			}

			foreach ($Database in $Databases) {
				Write-Verbose "Updating statistics on database $Database."

				try {
					$StatisticsProperties = $Database.ExecuteWithResults($QueryString)

					if ($StatisticsProperties.Tables[0].Rows.Count -eq 0) {
						continue
					}

					foreach ($Row in $StatisticsProperties.Tables[0]) {
						if ([string]::IsNullOrEmpty($StatisticsOptions)) {
							$SqlNonQuery = [string]::Format('UPDATE STATISTICS [{0}].[{1}] [{2}];', $Row.SchemaName, $Row.ObjectName, $Row.StatisticsName)
						} else {
							$SqlNonQuery = [string]::Format('UPDATE STATISTICS [{0}].[{1}] [{2}] WITH {3};', $Row.SchemaName, $Row.ObjectName, $Row.StatisticsName, $StatisticsOptions)
						}

						$Output = [SqlServerMaintenance.TableStatistics]::New()

						$Output.DatabaseName = $Database
						$Output.SchemaName = $Row.SchemaName
						$Output.ObjectName = $Row.ObjectName
						$Output.StatisticsName = $Row.StatisticsName

						if ($Row.RowCount -isnot [System.DBNull]) {
							$Output.RowCount = $Row.RowCount
						}

						if ($Row.ModificationCount -isnot [System.DBNull]) {
							$Output.ModificationCount = $Row.ModificationCount
						}

						$Output.StatisticsOptions = $StatisticsOptions

						if ($Row.ModificationCount -is [System.DBNull]) {
							$Output.Method = 'NullModificationCount'
						} else {
							if ($PSCmdlet.ParameterSetName -in $StaticSetArray) {
								if ($Row.RowCount -ge $RowCountThreshold -and $Row.ModificationCount -ge $ModificationCountThreshold) {
									$Output.Method = 'StaticThreshold'
									$Output.RowCountThreshold = $RowCountThreshold
									$Output.ModificationCountThreshold = $ModificationCountThreshold
								} else {
									$Output.Method = 'None'
								}
							} else {
								if ($Row.ModificationCount -ge $Row.DynamicThreshold) {
									$Output.Method = 'DynamicThreshold'
									$Output.ModificationCountThreshold = $Row.DynamicThreshold
								} else {
									$Output.Method = 'None'
								}
							}
						}

						$Output

						try {
							if ($Output.Method -ne 'None') {
								if ($PSCmdlet.ShouldProcess($Row.ObjectName, "Execute update statistic $($Row.StatisticsName)")) {
									$Database.ExecuteNonQuery($SqlNonQuery)
								}
							}
						}
						catch {
							$ErrorRecord = $_

							switch ($Script:OutputMethod) {
								'ConsoleHost' {
									$PSCmdlet.WriteError($ErrorRecord)
								}
								Default {
									$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

									$SummaryItem = [ordered]@{
										'SqlInstance' = $SmoServerObject.Name
										'DatabaseName' = $Database.Name
										'TableName' = [string]::Format('[{0}].[{1}]', $Row.SchemaName, $Row.ObjectName)
									}

									$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

									$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

									$MailMessageParameters.Add('Subject', 'SQL Statistics Maintenance Failure')
									$MailMessageParameters.Add('Body', $EmailBody)

									Send-MailToolMessage @MailMessageParameters
								}
							}
						}
					}

					foreach ($Key in $ResultsColumns.Keys) {
						$DataColumn = [Data.DataColumn]::New()

						$DataColumn.ColumnName = $Key
						$DataColumn.DataType = [System.Type]::GetType($ResultsColumns[$Key])

						$StatisticsProperties.Tables[0].Columns.Add($DataColumn)

						$DataColumn.Dispose()
					}

					$StatisticsProperties.Tables[0].Columns.Remove('DynamicThreshold')
					$StatisticsProperties.Tables[0].Columns.Remove('DynamicThresholdPercent')

					$StatisticsPropertiesResult = $Database.ExecuteWithResults($QueryString)

					foreach ($Row in $StatisticsPropertiesResult.Tables[0]) {
						$StatisticsPropertiesRow = $StatisticsProperties.Tables[0].where({$_.SchemaName -eq $Row.SchemaName -and $_.ObjectName -eq $Row.ObjectName -and $_.StatisticsName -eq $Row.StatisticsName})

						if ($StatisticsPropertiesRow.Count -gt 0) {
							$StatisticsPropertiesRow[0].RowCountResult = $Row.RowCount
							$StatisticsPropertiesRow[0].RowsSampledResult = $Row.RowsSampled
							$StatisticsPropertiesRow[0].LastUpdatedResult = $Row.LastUpdated
							$StatisticsPropertiesRow[0].ModificationCountResult = $Row.ModificationCount
						}
					}

					if ($MaintenanceDatabaseStatus.AdminDatabase) {
						if ($PSCmdlet.ShouldProcess($Database.Name, 'Bulk Copy table statistics results')) {
							$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

							$SqlClientBulkCopyParameters = @{
								'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
								'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTableName)
								'DataTable' = $StatisticsProperties.Tables[0]
							}

							Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SmoServerObject.Name
								'DatabaseName' = $Database.Name
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Statistics Maintenance Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Statistics Maintenance Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceArray) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Move-SqlBackupFile {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$SourcePath,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$DestinationPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, 1440)]
		[int]$FileAge = 15
	)

	begin {
		$FileProperties = @(
			'FullName',
			@{N='DestinationPath';E={ Join-Path -Path $DestinationPath.FullName -ChildPath $($_.FullName).Replace($SourcePath.FullName, '') }}
		)
	}

	process {
		try {
			[System.DateTimeOffset]$RetentionDate = $([DateTime]::Now).ToUniversalTime().AddMinutes(-$FileAge)

			[SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFiles = Get-SqlBackupFile -Path $SourcePath

			$Items = $SqlBackupFiles.where({$_.BackupDate -lt $RetentionDate}) | Select-Object $FileProperties

			foreach ($Item in $Items) {
				Write-Verbose $Item.FullName

				if ($PSCmdlet.ShouldProcess($Item.FullName, 'Moving file')) {
					$ParentDirectory = Split-Path -Path $Item.DestinationPath

					[void][System.IO.Directory]::CreateDirectory($ParentDirectory)

					[System.IO.File]::Move($Item.FullName, $Item.DestinationPath, $true)
				}
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Move-SqlDatabaseTable {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Table'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Table'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$FileGroupName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Table'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Table'
		)]
		[ValidateLength(1,128)]
		[string]$SchemaName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Table'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Table'
		)]
		[ValidateLength(1,128)]
		[string]$TableName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_Index'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_Index'
		)]
		[ValidateLength(1,128)]
		[string]$IndexName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance', 'ServerInstance_Index')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$DatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $DatabaseName

			if ($DatabaseObject.FileGroups.Name -NotContains $FileGroupName) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('File group not found.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$FileGroupName
				)
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$TempIndexName = 'Temp'
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('SchemaName')) {
				if ($PSBoundParameters.ContainsKey('TableName')) {
					$Tables = $DatabaseObject.Tables.Where({$_.Schema -eq $SchemaName -and $_.Name -in $TableName})
				} else {
					$Tables = $DatabaseObject.Tables.Where({$_.Schema -eq $SchemaName})
				}
			} else {
				[Microsoft.SqlServer.Management.Smo.Table[]]$Tables = $DatabaseObject.Tables
			}

			$ProgressParameters = @{
				'Id' = 0
				'Activity' = 'Moving tables'
				'CurrentOperation' = ''
				'Status' = [string]::Format('Table {0} of {1}', 0, $Tables.Count)
				'PercentComplete' = 0
			}

			foreach ($Table in $Tables) {
				$ProgressParameters.Status = [string]::Format('Table {0} of {1}', $Tables.IndexOf($Table) + 1, $Tables.Count)
				$ProgressParameters.CurrentOperation = [string]::Format('Moving table: {0}', $Table)
				$ProgressParameters.PercentComplete = $Tables.IndexOf($Table) / $Tables.Count * 100

				Write-Verbose $ProgressParameters.CurrentOperation
				Write-Progress @ProgressParameters

				try {
					if ($Table.Columns.Where({$_.DataType.MaximumLength -eq -1}).Count -gt 0) {
						Write-Warning "Table $($Table.Name) contains LOB columns. LOB column data are not moved and will remain in their current location."
					}

					#Region Move Hash Table
					if ($Table.HasClusteredIndex -eq $false -and -not $PSBoundParameters.ContainsKey('IndexName')) {
						$ProgressParameters1 = @{
							'Id' = 1
							'ParentID' = 0
							'Activity' = 'Moving hash table'
							'Status' = [string]::Format('Step {0} of {1}', 0, 1)
							'CurrentOperation' = ''
							'PercentComplete' = 0
						}

						if ($Table.FileGroup -ne $FileGroupName) {
							try {
								Write-Verbose $ProgressParameters1.CurrentOperation
								Write-Progress @ProgressParameters1

								$Columns = $Table.Columns.Where({$_.DataType.MaximumLength -ne -1})

								if ($Columns.Count -eq 0) {
									$PSCmdlet.WriteError(
										[System.Management.Automation.ErrorRecord]::New(
											[Exception]::New('Hashtable does not have indexable column.'),
											'1',
											[System.Management.Automation.ErrorCategory]::InvalidOperation,
											$Table.Name
										)
									)

									Continue
								}

								if ($PSCmdlet.ShouldProcess($Table.Name, 'Move heap table.')) {
									$SmoIndex = [Microsoft.SqlServer.Management.SMO.Index]::New($Table, $TempIndexName)
									$SmoIndex.IsClustered = $true

									$IndexedColumn = [Microsoft.SqlServer.Management.SMO.IndexedColumn]::New($SmoIndex, $Columns[0].Name, $true)

									$SmoIndex.IndexedColumns.Add($IndexedColumn)

									$SmoIndex.Create()
									$SmoIndex.DropAndMove($FileGroupName)
								}
							}
							catch {
								$PSCmdlet.WriteError($_)
							}
						}
					}
					#EndRegion

					#Region Move Indexes
					if ($PSBoundParameters.ContainsKey('IndexName')) {
						$Indexes = $Table.Indexes.Where({$_.name -in $IndexName -and $_.IndexType -ne 'HeapIndex'})
					} else {
						$Indexes = $Table.Indexes.Where({$_.IndexType -ne 'HeapIndex'})
					}

					$ProgressParameters1 = @{
						'Id' = 1
						'ParentID' = 0
						'Activity' = 'Moving Indexes'
						'Status' = [string]::Format('Step {0} of {1}', 0, $Indexes.Count)
						'CurrentOperation' = ''
						'PercentComplete' = 0
					}

					foreach ($Index in $Indexes) {
						try {
							$ProgressParameters1.Status = [string]::Format('Index {0} of {1}', $Indexes.IndexOf($Index) + 1, $Indexes.Count)
							$ProgressParameters1.CurrentOperation = [string]::Format('Moving Index: {0}', $Index.Name)
							$ProgressParameters1.PercentComplete = $Indexes.IndexOf($Index) / $Indexes.Count * 100

							Write-Verbose $ProgressParameters1.CurrentOperation
							Write-Progress @ProgressParameters1

							if ($Index.FileGroup -ne $FileGroupName) {
								if ($PSCmdlet.ShouldProcess($Index.Name, 'Move index.')) {
									$Index.FileGroup = $FileGroupName

									$Index.Recreate()
								}
							}
						}
						catch {
							$PSCmdlet.WriteError($_)
						}
					}
					#EndRegion
				}
				catch {
					$PSCmdlet.WriteError($_)
				}
				finally {
					Write-Progress -Id 1 -Activity 'Moving indexes' -Completed
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			Write-Progress -Id 0 -Activity 'Moving tables' -Completed

			$DatabaseObject.Refresh()
			$DatabaseObject.Tables.Refresh()

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Read-SqlAgentAlert {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Data.DataTable])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$Filter
	)

	begin {
		try {
			$SqlAgentAlertsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$SqlAgentAlertsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$SqlAgentAlertsTableName = $Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.TableName
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName $SqlAgentAlertsDatabaseName
			} else {
				$SqlConnection.ChangeDatabase($SqlAgentAlertsDatabaseName)
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommand' = 'SELECT @@SERVERNAME AS SqlServerName;'
				'DataSetName' = 'SqlServerName'
				'DataTableName' = 'SqlServerName'
				'OutputAs' = 'DataRow'
			}

			$SqlServerNameDataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlServerName = $SqlServerNameDataRow.SqlServerName
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Query Store Usage Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$Query_SqlAgentAlertEvent = 'SELECT SQLAgentAlertEventID
		,	EventDateTime
		,	ComputerName
		,	ServerName
		,	InstanceName
		,	SQLServerInstance
		,	ErrorNumber
		,	Severity
		,	ClientIPAddress
		,	MessageText
		,	SentDateTime
		FROM {0}.{1}
		WHERE SentDateTime IS NULL
		ORDER BY EventDateTime;'

		[string[]]$MessageColumns = @(
			'SqlAgentAlertEventID',
			'EventDateTime',
			'ServerName',
			'InstanceName',
			'SqlServerInstance',
			'ErrorNumber',
			'Severity',
			'ClientIPAddress',
			'MessageText'
		)
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommand' = [string]::Format($Query_SqlAgentAlertEvent, $SqlAgentAlertsSchemaName, $SqlAgentAlertsTableName)
				'DataSetName' = 'SqlAgentAlerts'
				'DataTableName' = $SqlAgentAlertsTableName
				'OutputAs' = 'DataSet'
			}

			$SqlAgentAlertsDataSet = Get-SqlClientDataSet @SqlClientDataSetParameters

			[System.Data.DataColumn[]]$KeyColumns = @($SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName].Columns['SqlAgentAlertEventID'])

			$SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName].PrimaryKey = $KeyColumns

			if ($SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName].Rows.Count -gt 0) {
				$UniqueErrorNumbers = $SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName].ErrorNumber | Select-Object -Unique

				$RegexPattern = '\[CLIENT:\s(?<ClientIPAddress>((25[0-5]|(2[0-4]|1\d|[1-9]|)\d)\.?\b){4})\]'
				$RegEx = [regex]::New($RegExPattern, [System.Text.RegularExpressions.RegexOptions]::Multiline)

				foreach ($DataRow in $SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName]) {
					$RegExMatches = $RegEx.Matches($DataRow.MessageText)

					if ($RegExMatches.Count -gt 0) {
						$RegExGroup = $RegExMatches.Groups.where({$_.Success -eq 'True' -and $_.Name -eq '0'})
						$ClientIPAddress = $RegExGroup.Groups.where({$_.Name -eq 'ClientIPAddress'}).Value

						if ($null -ne $ClientIPAddress) {
							$DataRow.ClientIPAddress = $ClientIPAddress
						}
					}
				}

				foreach ($ErrorNumber in $UniqueErrorNumbers) {
					$DataView = [System.Data.DataView]::New($SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName])

					if ($PSBoundParameters.ContainsKey('Filter')) {
						$DataView.RowFilter = [string]::Format('ErrorNumber = {0} AND ({1})', $ErrorNumber, $Filter)
					} else {
						$DataView.RowFilter = [string]::Format('ErrorNumber = {0}', $ErrorNumber)
					}

					$DataSet = [System.Data.DataSet]::New()
					$DataSet.DataSetName = 'SqlAgentAlerts'
					$DataSet.Tables.Add($DataView.ToTable($SqlAgentAlertsTableName, $false, $MessageColumns))

					$DataView.Dispose()

					if ($DataSet.Tables[$SqlAgentAlertsTableName].Rows.Count -eq 0) {
						continue
					}

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$DataSet.Tables
						}
						Default {
							if ($DataSet.Tables[$SqlAgentAlertsTableName].where({$_.ClientIPAddress -ne [System.DBNull]::Value}).Count -eq 0) {
								$DataSet.Tables[$SqlAgentAlertsTableName].Columns.Remove('ClientIPAddress')
							}

							$RecordXml = ConvertTo-RecordXML -InputObject $DataSet

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SqlServerName
							}

							$EmailBody = Build-MailBody -Xml $RecordXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'SQL Agent Alert Events')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}

					foreach ($DataRow in $DataSet.Tables[$SqlAgentAlertsTableName]) {
						$SqlAgentAlertsDataSet.Tables[$SqlAgentAlertsTableName].Rows.Find($DataRow.SqlAgentAlertEventID).SentDateTime = [System.DateTimeOffset]::Now
					}

					$DataSet.Dispose()
				}

				$SqlDataAdapter = [Microsoft.Data.SqlClient.SqlDataAdapter]::New($SqlAgentAlertsDataSet.ExtendedProperties['SqlCommand'], $SqlAgentAlertsDataSet.ExtendedProperties['SqlConnection'])

				$SqlCommandBuilder = [Microsoft.Data.SqlClient.SqlCommandBuilder]::New($SqlDataAdapter)

				$SqlDataAdapter.UpdateCommand = $SqlCommandBuilder.GetUpdateCommand()

				[void]$SqlDataAdapter.Update($SqlAgentAlertsDataSet, $SqlAgentAlertsTableName)
			} else {
				Write-Information 'No events found.'
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlServerName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Agent Alert Error')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if (Test-Path -Path Variable:\DataView) {
				$DataView.Dispose()
			}

			if (Test-Path -Path Variable:\DataSet) {
				$DataSet.Dispose()
			}

			if (Test-Path -Path Variable:\SqlDataAdapter) {
				$SqlDataAdapter.Dispose()
			}

			if (Test-Path -Path Variable:\SqlCommandBuilder) {
				$SqlCommandBuilder.Dispose()
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Remove-DbStatistic {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High',
		DefaultParameterSetName = 'Default-ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-SqlConnection'
		)]
		[ArgumentCompleter([ModuleArgumentCompleter])]
		[string]$StatisticsName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedStatistic-SqlConnection'
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$Retention
	)

	begin {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$AdminSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName

			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSBoundParameters.ContainsKey('ServerInstance')) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName $AdminDatabaseName
			} else {
				$SqlConnection.ChangeDatabase($AdminDatabaseName)
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommand' = 'SELECT @@SERVERNAME AS SqlServerName;'
				'DataSetName' = 'SqlServerName'
				'DataTableName' = 'SqlServerName'
				'OutputAs' = 'DataRow'
			}

			$SqlServerNameDataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlServerName = $SqlServerNameDataRow.SqlServerName
		}
		catch {
			$ErrorRecord = $_

			if ($PSBoundParameters.ContainsKey('ServerInstance')) {
				if (Test-Path -Path Variable:\SqlConnection) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove Database Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$DeleteByRetention = 'DELETE FROM [{0}].[{1}]
			WHERE [CollectionDate] < DATEADD(day, -{2}, SYSDATETIMEOFFSET());'

		$DeleteByNonExistentDatabase = 'DELETE s
			FROM [{0}].[{1}] s
			WHERE NOT EXISTS (
				SELECT 1
				FROM sys.databases
				WHERE name = s.DatabaseName
			);'
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('StatisticsName')) {
				$DbStatistics = $Script:PSMConfig.SelectNodes("//Config/AdminDatabase/Statistics/$StatisticsName")
			} else {
				$DbStatistics = $Script:PSMConfig.SelectNodes('//Config/AdminDatabase/Statistics/*')
			}

			foreach ($DbStatistic in $DbStatistics) {
				try {
					$SqlNonQuery = [string]::Format($DeleteByNonExistentDatabase, $AdminSchemaName, $DbStatistic.TableName)

					if ($PSCmdlet.ShouldProcess($DbStatistic.TableName, 'Remove records where database no longer exists')) {
						[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $SqlNonQuery -CommandTimeout 300)
					}

					if ($PSBoundParameters.ContainsKey('Retention')) {
						$SqlNonQuery = [string]::Format($DeleteByRetention, $AdminSchemaName, $DbStatistic.TableName, $Retention)
					} else {
						$SqlNonQuery = [string]::Format($DeleteByRetention, $AdminSchemaName, $DbStatistic.TableName, $DbStatistic.RetentionDays)
					}

					if ($PSCmdlet.ShouldProcess($DbStatistic.TableName, 'Remove records older than retention period')) {
						[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $SqlNonQuery -CommandTimeout 300)
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SqlServerName
								'DatabaseName' = $StatisticsDatabaseName
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'Remove Database Statistics Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlServerName
						'DatabaseName' = $StatisticsDatabaseName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove Database Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Remove-DbTest {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High',
		DefaultParameterSetName = 'Default-ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SqlConnection'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-SqlConnection'
		)]
		[ArgumentCompleter([ModuleArgumentCompleter])]
		[string]$TestName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-ServerInstance'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'NamedTest-SqlConnection'
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$Retention
	)

	begin {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$AdminSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName

			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSBoundParameters.ContainsKey('ServerInstance')) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName $AdminDatabaseName
			} else {
				$SqlConnection.ChangeDatabase($AdminDatabaseName)
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommand' = 'SELECT @@SERVERNAME AS SqlServerName;'
				'DataSetName' = 'SqlServerName'
				'DataTableName' = 'SqlServerName'
				'OutputAs' = 'DataRow'
			}

			$SqlServerNameDataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlServerName = $SqlServerNameDataRow.SqlServerName
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove Database Test Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$DeleteByRetention = 'DELETE FROM [{0}].[{1}]
			WHERE [CollectionDate] < DATEADD(day, -{2}, SYSDATETIMEOFFSET());'
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('TestName')) {
				$DbTests = $Script:PSMConfig.SelectNodes("//Config/AdminDatabase/Tests/$TestName")
			} else {
				$DbTests = $Script:PSMConfig.SelectNodes('//Config/AdminDatabase/Tests/*')
			}

			foreach ($DbTest in $DbTests) {
				try {
					if ($PSBoundParameters.ContainsKey('Retention')) {
						$SqlNonQuery = [string]::Format($DeleteByRetention, $AdminSchemaName, $DbTest.TableName, $Retention)
					} else {
						$SqlNonQuery = [string]::Format($DeleteByRetention, $AdminSchemaName, $DbTest.TableName, $DbTest.RetentionDays)
					}

					if ($PSCmdlet.ShouldProcess($DbTest.TableName, 'Remove records older than retention period')) {
						[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $SqlNonQuery -CommandTimeout 300)
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SqlServerName
								'DatabaseName' = $AdminDatabaseName
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'Remove Database Test Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlServerName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove Database Test Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Remove-LogShippedDatabase {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High',
		DefaultParameterSetName = 'Default-ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$PrimaryServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$SecondaryServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$PrimarySmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'Default-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SecondarySmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$AvailabilityGroupName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ConfigurationOnly-SmoServerObject'
		)]
		[Switch]$ConfigurationOnly,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'DropSecondaryDatabase-SmoServerObject'
		)]
		[switch]$DropSecondaryDatabase,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SetSecondaryWriteable-SmoServerObject'
		)]
		[switch]$SetSecondaryWriteable
	)

	begin {
		$Query_LSStagingFolder = "SELECT StagingFolder = backup_destination_directory
		FROM msdb.dbo.log_shipping_secondary
		WHERE primary_server = N'{1}'
			AND primary_database = N'{0}';"

		$Query_LSSecondary = "EXEC sp_delete_log_shipping_secondary_database
			@secondary_database = N'{0}_LS';

			EXEC sp_delete_log_shipping_secondary_primary
				@primary_server = N'{1}'
			,	@primary_database = N'{0}';

			EXEC msdb.dbo.sp_delete_database_backuphistory @database_name = N'{0}';"

		$Query_LSPrimary = "EXEC sp_delete_log_shipping_primary_secondary
				@primary_database = N'{0}'
			,	@secondary_server = N'{1}'
			,	@secondary_database = N'{0}_LS';

			EXEC sp_delete_log_shipping_primary_database
				@database = N'{0}';"

		if (-not $PSBoundParameters.ContainsKey('DropSecondaryDatabase')) {
			$DropSecondaryDatabase = $false
		}
	}

	process {
		try {
			$ServerInstanceParameterSets = @('ConfigurationOnly-ServerInstance', 'Default-ServerInstance', 'DropSecondaryDatabase-ServerInstance', 'SetSecondaryWriteable-ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $PrimaryServerInstance
					'DatabaseName' = 'master'
				}

				$PrimarySmoServer = Connect-SmoServer @SmoServerParameters

				$SmoServerParameters = @{
					'ServerInstance' = $SecondaryServerInstance
					'DatabaseName' = 'master'
				}

				$SecondarySmoServer = Connect-SmoServer @SmoServerParameters
			} else {
				$PrimarySmoServer = $PrimarySmoServerObject
				$SecondarySmoServer = $SecondarySmoServerObject
			}

			if ($PSBoundParameters.ContainsKey('AvailabilityGroupName')) {
				$FormatStringArray = @(
					$DatabaseName,
					$AvailabilityGroupName
				)
			} else {
				$FormatStringArray = @(
					$DatabaseName,
					$PrimaryServerInstance
				)
			}

			$SqlCommandText = [string]::Format($Query_LSStagingFolder, $FormatStringArray)

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SecondarySmoServer.ConnectionContext.SqlConnectionObject
				'SqlCommandText' = $SqlCommandText
				'OutputAs' = 'DataRow'
			}

			$StagingFolderResults = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlCommandText = [string]::Format($Query_LSSecondary, $FormatStringArray)

			if ($PSCmdlet.ShouldProcess($SecondaryServerInstance, 'Remove Log Shipping Secondary')) {
				$SecondarySmoServer.Databases['master'].ExecuteNonQuery($SqlCommandText)
			}

			if (-not $ConfigurationOnly) {
				if ($StagingFolderResults.Count -eq 0) {
					Write-Warning 'Unable to retrieve staging folder path.  Staging folder must be removed manually.'
				} else {
					if ($PSCmdlet.ShouldProcess($StagingFolderResults.StagingFolder, 'Remove Staging Folder')) {
						try {
							[System.IO.Directory]::Delete($StagingFolderResults.StagingFolder, $true)
						}
						catch {
							Write-Warning 'Unable to remove staging folder.  Staging folder must be removed manually.'
						}
					}
				}
			}

			if ($DropSecondaryDatabase) {
				if ("$($DatabaseName)_LS" -in $SecondarySmoServer.Databases.Name) {
					$DatabaseObject = Get-SmoDatabaseObject -ServerInstance $SecondaryServerInstance -DatabaseName "$($DatabaseName)_LS"

					if ($PSCmdlet.ShouldProcess("$($DatabaseName)_LS", 'Drop Secondary Database')) {
						$SecondarySmoServer.KillAllProcesses("$($DatabaseName)_LS")

						$DatabaseObject.Drop()
					}
				} else {
					$PSCmdlet.WriteError(
						[System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Database does not exist on secondary instance.'),
							'1',
							[System.Management.Automation.ErrorCategory]::ObjectNotFound,
							"$($DatabaseName)_LS"
						)
					)
				}
			} else {
				if (-not $ConfigurationOnly) {
					if ("$($DatabaseName)_LS" -in $SecondarySmoServer.Databases.Name) {
						$SqlCommandText = [string]::Format('RESTORE DATABASE [{0}_LS] WITH RECOVERY', $DatabaseName)

						if ($PSCmdlet.ShouldProcess("$($DatabaseName)_LS", 'Restore Secondary Database with Recovery')) {
							if ($SecondarySmoServer.Databases["$($DatabaseName)_LS"].Status -eq 'Normal, Standby') {
								if ($PSCmdlet.ShouldProcess("$($DatabaseName)_LS", 'Restore Secondary Database with recovery')) {
									$SecondarySmoServer.Databases['master'].ExecuteNonQuery($SqlCommandText)
								}
							}

							$DatabaseObject = Get-SmoDatabaseObject -ServerInstance $SecondaryServerInstance -DatabaseName "$($DatabaseName)_LS"

							if ($DatabaseObject.ReadOnly -eq $true) {
								$DatabaseObject.ReadOnly = $false
								$DatabaseObject.Alter()
							}

							if (-not $SetSecondaryWriteable) {
								$DatabaseObject.RecoveryModel = [Microsoft.SqlServer.Management.Smo.RecoveryModel]::Simple
								$DatabaseObject.Alter()

								$DatabaseObject.LogFiles.Shrink(16, [Microsoft.SqlServer.Management.Smo.ShrinkMethod]::Default)
								$DatabaseObject.Alter()

								$DatabaseObject.ReadOnly = $true
								$DatabaseObject.Alter()
							}

							$DatabaseObject.Refresh()
						}
					} else {
						$PSCmdlet.WriteError(
							[System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Database does not exist on secondary instance.'),
								'1',
								[System.Management.Automation.ErrorCategory]::ObjectNotFound,
								"$($DatabaseName)_LS"
							)
						)
					}
				}
			}

			$SqlCommandText = [string]::Format($Query_LSPrimary, $DatabaseName, $SecondaryServerInstance)

			if ($PSCmdlet.ShouldProcess($PrimaryServerInstance, 'Remove Log Shipping Primary')) {
				$PrimarySmoServer.Databases['master'].ExecuteNonQuery($SqlCommandText)
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\PrimarySmoServer) {
					if ($PrimarySmoServer -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $PrimarySmoServer
					}
				}

				if (Test-Path -Path Variable:\SecondarySmoServer) {
					if ($SecondarySmoServer -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SecondarySmoServer
					}
				}
			}
		}
	}

	end {
	}
}

function Remove-SqlAgentAlertHistory {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$Retention
	)

	begin {
		try {
			$AdminDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$SqlAgentAlertsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$SqlAgentAlertsTableName = $Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.TableName

			$ServerInstanceParameterSets = @('ServerInstance')

			if (-not $PSBoundParameters.ContainsKey('Retention')) {
				$Retention = $Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.RetentionDays
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName $AdminDatabaseName
			} else {
				$SqlConnection.ChangeDatabase($AdminDatabaseName)
			}

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'SqlCommand' = 'SELECT @@SERVERNAME AS SqlServerName;'
				'DataSetName' = 'SqlServerName'
				'DataTableName' = 'SqlServerName'
				'OutputAs' = 'DataRow'
			}

			$SqlServerNameDataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlServerName = $SqlServerNameDataRow.SqlServerName
		}
		catch {
			$ErrorRecord = $_

			if (Test-Path -Path Variable:\SqlConnection) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove SQL Agent Alert History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$DeleteByRetention = 'DELETE
		FROM [{0}].[{1}]
		WHERE EventDateTime < DATEADD(day, -{2}, SYSDATETIMEOFFSET())
			AND SentDateTime < DATEADD(day, -{2}, SYSDATETIMEOFFSET());'
	}

	process {
		try {
			$SqlNonQuery = [string]::Format($DeleteByRetention, $SqlAgentAlertsSchemaName, $SqlAgentAlertsTableName, $Retention)

			if ($PSCmdlet.ShouldProcess($SqlAgentAlertsTableName, 'Remove records older than retention period')) {
				[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $SqlNonQuery -CommandTimeout 300)
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlServerName
						'DatabaseName' = $SqlAgentAlertsTableName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove SQL Agent Alert History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Remove-SqlBackupFile {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidatePathExists('Container')]
		[System.IO.DirectoryInfo]$BackupPath,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, 365)]
		[int]$RetainDays = 30,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Switch]$Force
	)

	begin {
		if ($PSBoundParameters.ContainsKey('Confirm')) {
			if ($Force -and -not $Confirm){
				$ConfirmPreference = 'None'
			}
		} elseif ($Force) {
			$ConfirmPreference = 'None'
		}

		[scriptblock]$RemoveFileScriptBlock = {
			param($Path)
			if ([System.IO.File]::Exists($Path)) {
				Write-Verbose "Removing $Path."

				[System.IO.File]::Delete($Path)
			}
		}
	}

	process {
		try {
			if ($RetainDays -gt 0) {
				[System.IO.DirectoryInfo[]]$Folders = [System.IO.Directory]::GetDirectories($BackupPath, '*', [System.IO.SearchOption]::TopDirectoryOnly)
				[System.DateTimeOffset]$RetentionDate = $([DateTime]::Now).ToUniversalTime().AddDays(-$RetainDays)

				foreach ($Folder in $Folders) {
					Write-Verbose "Folder: $($Folder.Name)"

					try {
						$SqlBackupFileList = Get-SqlBackupFile -Path $Folder

						$SqlBackupFiles = [System.Collections.Generic.List[SqlServerMaintenance.BackupFileInfo]]::New()

						if ($null -ne $SqlBackupFileList) {
							$SqlBackupFiles.AddRange([SqlServerMaintenance.BackupFileInfo[]]$SqlBackupFileList)
						}

						if ($SqlBackupFiles.Count -gt 0) {
							$LastBackupDate = ($SqlBackupFiles | Measure-Object -Property BackupDate -Maximum).Maximum

							if ($LastBackupDate -lt $RetentionDate) {
								[SqlServerMaintenance.BackupFileInfo[]]$ExpiredItems = $SqlBackupFiles
							} else {
								$FullSqlBackupFiles = $SqlBackupFiles.where({$_.Extension -eq '.bak' -and $_.BackupDate -lt $RetentionDate})

								if ($FullSqlBackupFiles.Count -eq 0) {
									$ExpiredItems = @()
								} else {
									$FullBackupDate = ($FullSqlBackupFiles | Measure-Object -Property BackupDate -Maximum).Maximum

									$ExpiredItems = $SqlBackupFiles.where({$_.BackupDate -lt $FullBackupDate})
								}
							}

							if ($ExpiredItems.Count -gt 0) {
								foreach ($Item in $ExpiredItems.FullName) {
									if ($PSCmdlet.ShouldProcess($Item, 'Remove expired backup')) {
										Invoke-RetryScriptBlock -ScriptBlock $RemoveFileScriptBlock -Arguments @($Item)
									}
								}
							}
						}
					}
					catch {
						$ErrorRecord = $_

						switch ($Script:OutputMethod) {
							'ConsoleHost' {
								$PSCmdlet.WriteError($ErrorRecord)
							}
							Default {
								$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

								$SummaryItem = [ordered]@{
									'Folder' = $Folder.FullName
								}

								$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

								$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

								$MailMessageParameters.Add('Subject', 'SQL Backup Failure')
								$MailMessageParameters.Add('Body', $EmailBody)

								Send-MailToolMessage @MailMessageParameters
							}
						}

						Start-Sleep -Seconds 5
					}
				}
			}

			if ($PSCmdlet.ShouldProcess($BackupPath, 'Remove empty folders')) {
				foreach ($Directory in [System.IO.Directory]::GetDirectories($BackupPath)) {
					$FileCount = [System.IO.Directory]::GetFiles($Directory, '*', [System.IO.SearchOption]::TopDirectoryOnly).Count

					if ($FileCount -eq 0) {
						if ([System.IO.Directory]::Exists($Directory)) {
							[System.IO.Directory]::Delete($Directory, $true)
						}
					}
				}
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Remove-SqlDatabaseSnapshot {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServer'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $true,
			ValueFromPipelineByPropertyName = $true
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseSnapshotName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $ErrorRecord
		}
	}

	process {
		try {
			foreach ($DatabaseSnapshot in $DatabaseSnapshotName) {
				$Database = $SmoServerObject.Databases.Where({$_.Name -eq $DatabaseSnapshot -and $_.IsDatabaseSnapshot -eq $true})

				if ($Database.Count -eq 0) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[System.ArgumentException]::New('Snapshot not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$DatabaseSnapshotName
					)
				}

				if ($PSCmdlet.ShouldProcess($Database.Name, 'Drop Database Snapshot')) {
					$Database.Drop()
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Remove-SqlInstanceFileHistory {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServer'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[LogFileHistory[]]$LogFileHistory,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$RetentionInDays = 45
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$ErrorLogPath = $SmoServerObject.ErrorLogPath

			if (-not $([System.Uri]$ErrorLogPath).IsUnc) {
				if ([Environment]::MachineName -ne $SmoServerObject.NetName) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Remote SQL instance not supported.'),
						'1',
						[System.Management.Automation.ErrorCategory]::NotImplemented,
						$ErrorLogPath
					)
				}
			}

			if (-not $PSBoundParameters.ContainsKey('LogFileHistory')) {
				[LogFileHistory[]]$LogFileHistory = [LogFileHistory].GetEnumNames()
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Instance File History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}
		}

		[datetime]$DateTime = ([DateTime]::Now).AddDays(-$RetentionInDays)
	}

	process {
		try {
			$FileList = [System.Collections.Generic.List[string]]::New()

			switch ($LogFileHistory) {
				'AgentJobOutput' {
					$FileList.AddRange([System.IO.Directory]::GetFiles($ErrorLogPath, 'Job_*.log', [System.IO.SearchOption]::TopDirectoryOnly))
				}
				'Dump' {
					$FileList.AddRange([System.IO.Directory]::GetFiles($ErrorLogPath, '*.dmp', [System.IO.SearchOption]::TopDirectoryOnly))
				}
				'ExtendedEvent' {
					$FileList.AddRange([System.IO.Directory]::GetFiles($ErrorLogPath, '*.xel', [System.IO.SearchOption]::TopDirectoryOnly))
				}
				'Trace' {
					$FileList.AddRange([System.IO.Directory]::GetFiles($ErrorLogPath, '*.trc', [System.IO.SearchOption]::TopDirectoryOnly))
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Unknown log history.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidType,
						$LogFileHistory
					)
				}
			}

			foreach ($File in $FileList) {
				if ([System.IO.File]::GetLastWriteTime($File) -lt $DateTime) {
					if ($PSCmdlet.ShouldProcess($File, 'Log File History')) {
						try {
							[System.IO.File]::Delete($File)
						}
						catch [System.IO.IOException] {
							$PSCmdlet.WriteError($_)
						}
						catch {
							throw $_
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Instance File History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
	}

	end {
	}
}

function Remove-SqlInstanceHistory {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[LogHistory[]]$LogHistory,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(0, [int]::MaxValue)]
		[int]$RetentionInDays = 45
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName 'msdb'
			} else {
				$SqlConnection.ChangeDatabase('msdb')
			}

			$DataRow = Get-SqlClientDataSet -SqlConnection $SqlConnection -SqlCommandText 'SELECT @@SERVERNAME AS ServerName' -OutputAs DataRow

			$SqlInstanceName = $DataRow.ServerName

			if (-not $PSBoundParameters.ContainsKey('LogHistory')) {
				[LogHistory[]]$LogHistory = [LogHistory].GetEnumNames()
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove SQL Instance History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		[datetime]$DateTime = ([DateTime]::Now).AddDays(-$RetentionInDays)
	}

	process {
		try {
			foreach ($LogItem in $LogHistory) {
				try {
					Write-Verbose "Removing $LogItem logs."

					switch ($LogItem) {
						'AgentJob' {
							$SqlCommandText = [string]::Format("EXECUTE msdb.dbo.sp_purge_jobhistory @Oldest_date = '{0}';", $DateTime)
						}
						'Backup' {
							$SqlCommandText = [string]::Format("EXECUTE msdb.dbo.sp_delete_backuphistory @oldest_date = '{0}';", $DateTime)
						}
						'DatabaseMail' {
							$FormatString = "EXECUTE msdb.dbo.sysmail_delete_mailitems_sp @sent_before = '{0}';
								EXECUTE msdb.dbo.sysmail_delete_log_sp @logged_before = '{0}';"

							$SqlCommandText = [string]::Format($FormatString, $DateTime)
						}
						'LogShipping' {
							$SqlCommandText = "SELECT DISTINCT
									agent_id AS AgentID
								,	t.agent_type AS AgentType
								,	CAST(t.agent_type_desc AS varchar(10)) AS agent_type_desc
								FROM msdb.dbo.log_shipping_monitor_history_detail h
								INNER JOIN (VALUES(0,'backup'),(1,'copy'),(2,'restore')) AS t(agent_type, agent_type_desc) ON h.agent_type = t.agent_type;"

							$DataRow = Get-SqlClientDataSet -SqlConnection $SqlConnection -SqlCommandText $SqlCommandText -OutputAs DataRow

							$StringBuilder = [System.Text.StringBuilder]::New()

							$FormatString = 'EXECUTE master.dbo.sp_cleanup_log_shipping_history
							@agent_id = ''{0}'',
							@agent_type = {1};{2};'

							foreach ($Row in $DataRow) {
								[void]$StringBuilder.Append([string]::Format($FormatString, $Row.AgentID, $Row.AgentType, "`r`n"))
							}

							$SqlCommandText = $StringBuilder.ToString()
						}
						'MaintenancePlan' {
							$SqlCommandText = [string]::Format("EXECUTE msdb.dbo.sp_maintplan_delete_log @plan_id = null, @subplan_id = null, @oldest_time = '{0}';", $DateTime)
						}
						'MultiServerAdministration' {
							$SqlCommandText = [string]::Format("DELETE FROM msdb.dbo.sysdownloadlist WHERE date_downloaded <= '{0}';", $DateTime)
						}
						'PolicyBasedManagement' {
							$FormatString = "EXECUTE msdb.dbo.sp_syspolicy_purge_history;
								EXECUTE msdb.dbo.sp_syspolicy_delete_policy_execution_history @policy_id = NULL, @oldest_date = '{0}';"

							$SqlCommandText = [string]::Format($FormatString, $DateTime)
						}
						Default {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Unknown log history.'),
								'1',
								[System.Management.Automation.ErrorCategory]::InvalidType,
								$LogItem
							)
						}
					}

					if ($PSCmdlet.ShouldProcess($LogItem, 'Log History')) {
						if ($SqlCommandText -ne '') {
							$SqlConnection.ChangeDatabase('master')

							[void](Invoke-SqlClientNonQuery -SqlConnection $SqlConnection -SqlCommandText $SqlCommandText -CommandTimeout 300)
						}
					}
				}
				catch {
					$ErrorRecord = $_

					switch ($Script:OutputMethod) {
						'ConsoleHost' {
							$PSCmdlet.WriteError($ErrorRecord)
						}
						Default {
							$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

							$SummaryItem = [ordered]@{
								'SqlInstance' = $SqlInstanceName
								'SqlLogHistory' = $LogItem
							}

							$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

							$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

							$MailMessageParameters.Add('Subject', 'Remove SQL Instance History Failure')
							$MailMessageParameters.Add('Body', $EmailBody)

							Send-MailToolMessage @MailMessageParameters
						}
					}
				}
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SqlInstanceName
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'Remove SQL Instance History Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Resize-DatabaseLogicalFile {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'LogicalFile-ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'FileGroup-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'LogicalFile-ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'FileGroup-SmoServer'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'LogicalFile-SmoServer'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'FileGroup-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'FileGroup-SmoServer'
		)]
		[ValidateLength(1,128)]
		[string]$FileGroupName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'LogicalFile-ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'LogicalFile-SmoServer'
		)]
		[ValidateLength(1,128)]
		[string]$LogicalFileName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$LogicalFileSize,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Microsoft.SqlServer.Management.Smo.ShrinkMethod]$ShrinkMethod = 'Default'
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('FileGroup-ServerInstance', 'LogicalFile-ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
					'StatementTimeout' = 0
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoDatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $DatabaseName

			if ($SmoDatabaseObject.Status -ne 'Normal') {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not online.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}

			if ($SmoDatabaseObject.ReadOnly -eq $true -or $SmoDatabaseObject.IsUpdateable -eq $false) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not writable.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}

			if ($SmoDatabaseObject.IsAccessible -eq $false) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not accessible.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoDatabaseObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('FileGroupName')) {
				if ($FileGroupName -NotIn $SmoDatabaseObject.FileGroups.Name) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('File group not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$FileGroupName
					)
				}

				$LogicalFiles = $SmoDatabaseObject.FileGroups[$FileGroupName].Files
			}

			if ($PSBoundParameters.ContainsKey('LogicalFileName')) {
				$LogicalFiles = $SmoDatabaseObject.FileGroups.Files.where({$_.Name -eq $LogicalFileName})

				if ($LogicalFiles.Count -eq 0) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Logical file not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$LogicalFileName
					)
				}
			}

			if ($LogicalFiles.where({$_.Size -gt $LogicalFileSize * 1024}).Count -gt 0) {
				$LargerUsedLogicalFiles = $LogicalFiles.where({$_.UsedSpace -gt $LogicalFileSize * 1024})

				if ($LargerUsedLogicalFiles.Count -gt 0) {
					$LargestUsedLogicalFile = 0

					foreach ($LogicalFile in $LargerUsedLogicalFiles) {
						$LargestUsedLogicalFile = [System.Math]::Max($LargestUsedLogicalFile, $LogicalFile.UsedSpace)
					}

					$LogicalFileSize = [System.Math]::Ceiling($LargestUsedLogicalFile / 1024)

					Write-Warning "Adjusted logical file size to $LogicalFileSize MB based on the largest used logical file."
				}
			}

			if ($LogicalFiles.where({$_.Size -eq $LogicalFileSize * 1024}).Count -eq $LogicalFiles.Count) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('The new size must greater than or less than one or more logical files.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$LogicalFileSize
				)
			}

			foreach ($LogicalFile in $LogicalFiles) {
				switch ($LogicalFile.Size / 1024) {
					{$_ -lt $LogicalFileSize} {
						$LogicalFile.Size = $LogicalFileSize * 1024

						if ($PSCmdlet.ShouldProcess($LogicalFile.Name, 'Resize logical file')) {
							$LogicalFile.Alter()
						}
					}

					{$_ -gt $LogicalFileSize} {
						if ($PSCmdlet.ShouldProcess($LogicalFile.Name, 'Resize logical file')) {
							$LogicalFile.Shrink($LogicalFileSize, $ShrinkMethod)
						}
					}

					Default {
						Write-Verbose 'The size is already the desired size.'
					}
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Resize-DatabaseTransactionLog {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServer'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseName,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, [int]::MaxValue)]
		[int]$LogFileSize,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Microsoft.SqlServer.Management.Smo.ShrinkMethod]$ShrinkMethod = 'Default',

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateRange(1, 1440)]
		[Int16]$TransactionLogBackupInterval = 15
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoDatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName $DatabaseName

			if ($SmoDatabaseObject.Status -ne 'Normal') {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not online.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}

			if ($SmoDatabaseObject.ReadOnly -eq $true -or $SmoDatabaseObject.IsUpdateable -eq $false) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not writable.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}

			if ($SmoDatabaseObject.IsAccessible -eq $false) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Database is not accessible.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}

			if ($SmoDatabaseObject.LogFiles.Count -gt 1) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('More than 1 transaction log file exists.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$SmoDatabaseObject.Name
				)
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoDatabaseObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$TotalRetries = 5
	}

	process {
		try {
			$LogFileObject = $SmoDatabaseObject.LogFiles[0]

			switch ($LogFileObject.Size / 1024) {
				{$_ -lt $LogFileSize} {
					$LogFileObject.Size = $LogFileSize * 1024

					$LogFileObject.Alter()
				}

				{$_ -gt $LogFileSize} {
					$DatabaseTransactionLogInfo = Get-DatabaseTransactionLogInfo -SqlConnection $SmoServerObject.ConnectionContext.SqlConnectionObject -DatabaseName $DatabaseName

					$VLFSizes = $DatabaseTransactionLogInfo | Select-Object VlfCreateLsn, @{N='RunningSizeMB';E={[Math]::Ceiling($_.RunningSizeMB)}}

					$VLFBoundary = $VLFSizes.where({$_.RunningSizeMB -ge $LogFileSize})[0]
					[int]$LogFileAdjustedSize = $VLFBoundary.RunningSizeMB

					if ($VLFBoundary.VlfCreateLsn -eq '00000000:00000000:0000') {
						$InitialVLFBoundary = $VLFSizes.where({$_.VlfCreateLsn -eq '00000000:00000000:0000'}) | Select-Object -Last 1
						[int]$InitialLogSize = $InitialVLFBoundary.RunningSizeMB

						if ($LogFileSize -lt $InitialLogSize) {
							Write-Warning "Log file size cannot be lower than initial log file size.  Target size being adjusted to $($InitialLogSize)MB."

							$LogFileAdjustedSize = $InitialLogSize
						}
					}

					if ($VLFBoundary.RunningSizeMB -gt $LogFileSize) {
						Write-Warning "Log file size being adjusted to VLF boundary.  Size will be $($LogFileAdjustedSize)MB."
					}

					if ($LogFileAdjustedSize -eq [Math]::Ceiling($LogFileObject.Size / 1024)) {
						throw [System.Management.Automation.ErrorRecord]::New(
							[Exception]::New('Adjusted size is equal to current log file size.'),
							'1',
							[System.Management.Automation.ErrorCategory]::InvalidOperation,
							$LogFileObject.Name
						)
					}

					if ($SmoDatabaseObject.RecoveryModel -eq 'Simple') {
						$RetryDelay = 5
						$ProgressStatus = 'Pause'
					} else {
						$RetryDelay = $TransactionLogBackupInterval * 60
						$ProgressStatus = 'Waiting for next transaction log backup'
						$LastLogBackupDate = $SmoDatabaseObject.LastLogBackupDate
					}

					if ($PSCmdlet.ShouldProcess($LogFileObject.Name, 'Resize transaction log file')) {
						for ($i = 0; $i -lt $TotalRetries; $i++) {
							$SmoDatabaseObject.Checkpoint()

							$LogFileObject.Shrink($LogFileAdjustedSize - 1, $ShrinkMethod)
							$LogFileObject.Refresh()

							if ($LogFileAdjustedSize -eq [Math]::Ceiling($LogFileObject.Size / 1024)) {
								break
							}

							$EndDelay = ([DateTime]::Now).AddSeconds($RetryDelay)

							:RetryDelay Do {
								try {
									$ProgressParameters = @{
										'Id' = 0
										'Activity' = [string]::Format('Retry {0} of {1}', ($i + 1), $TotalRetries)
										'Status' = $ProgressStatus
										'PercentComplete' = 100 - ((New-TimeSpan -Start ([DateTime]::Now) -End $EndDelay).TotalSeconds / $RetryDelay * 100)
										'SecondsRemaining' = (New-TimeSpan -Start ([DateTime]::Now) -End $EndDelay).TotalSeconds
									}

									Write-Progress @ProgressParameters

									if ($SmoDatabaseObject.RecoveryModel -ne 'Simple') {
										$SmoDatabaseObject.Refresh()

										if ($SmoDatabaseObject.LastLogBackupDate -gt $LastLogBackupDate) {
											$LastLogBackupDate = $SmoDatabaseObject.LastLogBackupDate

											break RetryDelay
										}
									}
								}
								catch {
									throw $_
								}
								finally {
									Write-Progress -Id 0 -Completed
								}
							} Until (([DateTime]::Now) -ge $EndDelay)
						}

						if ($LogFileAdjustedSize -ne [Math]::Ceiling($LogFileObject.Size / 1024)) {
							throw [System.Management.Automation.ErrorRecord]::New(
								[Exception]::New('Unable to resize transaction log to requested size.'),
								'2',
								[System.Management.Automation.ErrorCategory]::InvalidResult,
								$LogFileObject.Name
							)
						}
					}
				}

				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('The new size must greater than or less than the current log file size.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidOperation,
						$LogFileObject.Name
					)
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Restore-SqlDatabaseSnapshot {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'High',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $true,
			ValueFromPipelineByPropertyName = $true
		)]
		[ValidateLength(1,128)]
		[string]$DatabaseSnapshotName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}
		}
		catch {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			throw $_
		}

		$DDLFormatString = "USE master;
		RESTORE DATABASE [{0}]
		FROM DATABASE_SNAPSHOT = '{1}';"
	}

	process {
		try {
			$Database = $SmoServerObject.Databases.where({$_.Name -eq $DatabaseSnapshotName -and $_.IsDatabaseSnapshot -eq $true})

			if ($Database.Count -eq 0) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[System.ArgumentException]::New('Snapshot not found.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$DatabaseSnapshotName
				)
			}

			if ($SmoServerObject.Databases.where({$_.DatabaseSnapshotBaseName -eq $Database.DatabaseSnapshotBaseName}).Count -gt 1) {
				throw [System.Management.Automation.ErrorRecord]::New(
					[System.ArgumentException]::New('Database contains multiple snapshots.'),
					'1',
					[System.Management.Automation.ErrorCategory]::InvalidOperation,
					$Database.DatabaseSnapshotBaseName
				)
			}

			$RestoreSnapshotDDL = [string]::Format($DDLFormatString, $Database.DatabaseSnapshotBaseName, $DatabaseSnapshotName)

			if ($PSCmdlet.ShouldProcess($DatabaseSnapshotName, 'Restore Database Snapshot')) {
				[void]$(Invoke-SqlClientNonQuery -SqlConnection $SmoServerObject.ConnectionContext.SqlConnectionObject -SqlCommandText $RestoreSnapshotDDL -CommandTimeout 0)

				Get-SqlDatabaseSnapshot -SmoServerObject $SmoServerObject -DatabaseSnapshotName $DatabaseSnapshotName
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Save-SqlInstanceDatabaseStatistic {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.Database.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Maintenance database not found.  Database is required for testing backups.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$StatisticsDatabaseName
				)
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Database Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$FilesProperties = @(
			@{N='CollectionDate';E={[System.DateTimeOffset]::Now}},
			@{N='DatabaseName';E={if ($_.Urn.Type -eq 'LogFile') {$_.Parent.Name} else {$_.Parent.Parent.Name}}},
			@{N='DatabaseGuid';E={if ($_.Urn.Type -eq 'LogFile') {$_.Parent.DatabaseGuid} else {$_.Parent.Parent.DatabaseGuid}}},
			@{N='LogicalFileName';E={$_.Name}},
			@{N='PhysicalFileName';E={$_.FileName}},
			@{N='IsPrimaryFile';E={if ($_.Urn.Type -eq 'LogFile') {$false} else {$_.IsPrimaryFile}}},
			@{N='IsLogFile';E={if ($_.Urn.Type -eq 'LogFile') {$true} else {$false}}},
			'IsOffline',
			@{N='IsReadOnly';E={if ($_.Urn.Type -eq 'LogFile') {$_.Parent.ReadOnly} else {$_.Parent.Parent.ReadOnly}}},
			@{N='RecoveryModel';E={if ($_.Urn.Type -eq 'LogFile') {$_.Parent.RecoveryModel} else {$_.Parent.Parent.RecoveryModel}}},
			@{N='CompatibilityLevel';E={if ($_.Urn.Type -eq 'LogFile') {$_.Parent.CompatibilityLevel} else {$_.Parent.Parent.CompatibilityLevel}}},
			@{N='FileSizeMB';E={$_.Size / 1024}},
			@{N='UsedSpaceMB';E={$_.UsedSpace / 1024}},
			@{N='GrowthMB';E={$_.Growth / 1024}}
		)
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.IsAccessible -and $_.Status -NotIn 'Offline', 'Offline, AutoClosed', 'Restoring'})

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to save database statistics on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			if ($Databases.Count -gt 0) {
				$DataFiles = $Databases.FileGroups.Files | Select-Object $FilesProperties
				$LogFiles = $Databases.LogFiles | Select-Object $FilesProperties

				$DataTable = [System.Data.DataTable]::New()

				foreach ($PropertyName in $DataFiles[0].PSObject.Properties.Name) {
					$DataColumn = [System.Data.DataColumn]::New($PropertyName)

					$DataTable.columns.Add($DataColumn)

					$DataColumn.Dispose()
				}

				foreach ($DataFile in $DataFiles) {
					$NewRow = $DataTable.NewRow()

					foreach ($Property in $DataFile.PSObject.Properties) {
						$NewRow[$Property.Name] = $DataFile."$($Property.Name)"
					}

					$DataTable.Rows.Add($NewRow)
				}

				foreach ($LogFile in $LogFiles) {
					$NewRow = $DataTable.NewRow()

					foreach ($Property in $LogFile.PSObject.Properties) {
						$NewRow[$Property.Name] = $LogFile."$($Property.Name)"
					}

					$DataTable.Rows.Add($NewRow)
				}

				$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

				$SqlClientBulkCopyParameters = @{
					'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
					'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTableName)
					'DataTable' = $DataTable
				}

				Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					if ($PSBoundParameters.ContainsKey('DatabaseName')) {
						$SummaryItem.Add('DatabaseName', $DatabaseName)
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Database Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if (Test-Path -Path Variable:\DataTable) {
				$DataTable.Dispose()
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Save-SqlInstanceQueryStoreOption {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $false,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$SmoServerObject.Databases.Refresh()

			$StatisticsDatabaseName = $Script:PSMConfig.Config.AdminDatabase.DatabaseName
			$StatisticsSchemaName = $Script:PSMConfig.Config.AdminDatabase.SchemaName
			$StatisticsTableName = $Script:PSMConfig.Config.AdminDatabase.Statistics.QueryStore.TableName

			$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject

			if ($MaintenanceDatabaseStatus.AdminDatabase) {
				if ($MaintenanceDatabaseStatus.UpgradeRequired) {
					Update-MaintenanceDatabase -SmoServerObject $SmoServerObject -Version $MaintenanceDatabaseStatus.Version -Confirm:$false

					$MaintenanceDatabaseStatus = Test-MaintenanceDatabase -SmoServerObject $SmoServerObject
				}
			} else {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('Maintenance database not found.  Database is required for testing backups.'),
					'1',
					[System.Management.Automation.ErrorCategory]::ObjectNotFound,
					$StatisticsDatabaseName
				)
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SmoServerObject) {
					if ($SmoServerObject -is [Microsoft.SqlServer.Management.Smo.Server]) {
						Disconnect-SmoServer -SmoServerObject $SmoServerObject
					}
				}
			}

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
						if ($ServerInstance -in @('.', '(local)')) {
							$SummaryItem = [ordered]@{
								'SqlInstance' = [System.Net.Dns]::GetHostName()
							}
						} else {
							$SummaryItem = [ordered]@{
								'SqlInstance' = $ServerInstance
							}
						}
					} else {
						$SummaryItem = [ordered]@{
							'SqlInstance' = $SmoServerObject.Name
						}
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Query Store Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters

					throw $ErrorRecord
				}
			}
		}

		$QueryStoreProperties = @(
			@{N='CollectionDate';E={[System.DateTimeOffset]::Now}},
			@{N='DatabaseName';E={$_.Parent.Name}},
			'DesiredState',
			'ActualState',
			'ReadOnlyReason',
			'CurrentStorageSizeInMB',
			'MaxStorageSizeInMB'
			<#
			'DataFlushIntervalInSeconds',
			'StatisticsCollectionIntervalInMinutes',
			'StaleQueryThresholdInDays',
			'MaxPlansPerQuery',
			'QueryCaptureMode',
			'SizeBasedCleanupMode',
			'WaitStatsCaptureMode',
			'CapturePolicyExecutionCount',
			'CapturePolicyTotalCompileCpuTimeInMS',
			'CapturePolicyTotalExecutionCpuTimeInMS',
			'CapturePolicyStaleThresholdInHrs'
			#>
		)
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.IsAccessible -and $_.Name -NotIn 'master', 'tempdb'})

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to save query store options on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			$QueryStoreOptions = $Databases.QueryStoreOptions.where({$_.DesiredState -NotIn 'Off', $null}) | Select-Object $QueryStoreProperties

			if ($null -ne $QueryStoreOptions) {
				$DataTable = [System.Data.DataTable]::New()

				foreach ($PropertyName in $QueryStoreOptions[0].PSObject.Properties.Name) {
					$DataColumn = [System.Data.DataColumn]::New($PropertyName)

					$DataTable.columns.Add($DataColumn)

					$DataColumn.Dispose()
				}

				foreach ($QueryStoreOption in $QueryStoreOptions) {
					$NewRow = $DataTable.NewRow()

					foreach ($Property in $QueryStoreOption.PSObject.Properties) {
						$NewRow[$Property.Name] = $QueryStoreOption."$($Property.Name)"
					}

					$DataTable.Rows.Add($NewRow)
				}

				$SmoServerObject.ConnectionContext.SqlConnectionObject.ChangeDatabase($StatisticsDatabaseName)

				$SqlClientBulkCopyParameters = @{
					'SqlConnection' = $SmoServerObject.ConnectionContext.SqlConnectionObject
					'TableName' = [string]::Format('[{0}].[{1}]', $StatisticsSchemaName, $StatisticsTableName)
					'DataTable' = $DataTable
				}

				Invoke-SqlClientBulkCopy @SqlClientBulkCopyParameters
			}
		}
		catch {
			$ErrorRecord = $_

			switch ($Script:OutputMethod) {
				'ConsoleHost' {
					throw $ErrorRecord
				}
				Default {
					$ErrorXml = ConvertTo-ErrorXML -ErrorObject $ErrorRecord

					$SummaryItem = [ordered]@{
						'SqlInstance' = $SmoServerObject.Name
					}

					if ($PSBoundParameters.ContainsKey('DatabaseName')) {
						$SummaryItem.Add('DatabaseName', $DatabaseName)
					}

					$EmailBody = Build-MailBody -Xml $ErrorXml -SummaryItem $SummaryItem

					$MailMessageParameters = $Script:BaseMailMessageParameters.PSObject.Copy()

					$MailMessageParameters.Add('Subject', 'SQL Query Store Statistics Failure')
					$MailMessageParameters.Add('Body', $EmailBody)

					Send-MailToolMessage @MailMessageParameters
				}
			}
		}
		finally {
			if (Test-Path -Path Variable:\DataTable) {
				$DataTable.Dispose()
			}

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $SmoServerObject
			}
		}
	}

	end {
	}
}

function Send-DatabaseMail {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([SqlServerMaintenance.DatabaseMailItem])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SqlConnection'
		)]
		[Microsoft.Data.SqlClient.SqlConnection]$SqlConnection,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1, 128)]
		[string]$DatabaseMailProfileName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Net.Mail.MailAddress]$MailFrom,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Net.Mail.MailAddress[]]$MailTo,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Net.Mail.MailAddress]$ReplyTo,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Net.Mail.MailAddress[]]$CarbonCopy,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[Net.Mail.MailAddress[]]$BlindCarbonCopy,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1, 78)]
		[string]$Subject,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[string]$Body,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[switch]$BodyAsHtml,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[System.Net.Mail.MailPriority]$Priority = 'Normal',

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[DbMailSensitivity]$Sensitivity
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SqlConnection = Connect-SqlServerInstance -ServerInstance $ServerInstance -DatabaseName 'master'
			}
		}
		catch {
			$ErrorRecord = $_

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				if (Test-Path -Path Variable:\SqlConnection) {
					Disconnect-SqlServerInstance -SqlConnection $SqlConnection
				}
			}

			throw $ErrorRecord
		}
	}

	process {
		try {
			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'DatabaseName' = 'master'
				'SqlCommandText' = 'SELECT @@SERVERNAME AS ServerName;'
				'OutputAs' = 'DataRow'
			}

			$DataRow = Get-SqlClientDataSet @SqlClientDataSetParameters

			$SqlParameterList = [System.Collections.Generic.List[Microsoft.Data.SqlClient.SqlParameter]]::New()

			#Region Procedure Parameter Binding
			$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@mailitem_id', [System.Data.SqlDbType]::int)
			$SqlParameter.Direction = [System.Data.ParameterDirection]::Output

			$SqlParameterList.Add($SqlParameter)

			if ($PSBoundParameters.ContainsKey('DatabaseMailProfileName')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@profile_name', [System.Data.SqlDbType]::VarChar, 128)
				$SqlParameter.Value = $DatabaseMailProfileName

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('MailFrom')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@from_address', [System.Data.SqlDbType]::VarChar, -1)
				$SqlParameter.Value = $MailFrom.ToString()

				$SqlParameterList.Add($SqlParameter)
			}

			$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@recipients', [System.Data.SqlDbType]::VarChar, -1)
			$SqlParameter.Value = $($MailTo -join ';')

			$SqlParameterList.Add($SqlParameter)

			if ($PSBoundParameters.ContainsKey('ReplyTo')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@reply_to', [System.Data.SqlDbType]::VarChar, -1)
				$SqlParameter.Value = $ReplyTo.ToString()

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('CarbonCopy')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@copy_recipients', [System.Data.SqlDbType]::VarChar, -1)
				$SqlParameter.Value = $($CarbonCopy -join ';')

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('BlindCarbonCopy')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@blind_copy_recipients', [System.Data.SqlDbType]::VarChar, -1)
				$SqlParameter.Value = $($BlindCarbonCopy -join ';')

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('Subject')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@subject', [System.Data.SqlDbType]::NVarChar, 255)
				$SqlParameter.Value = $Subject

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('Body')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@body', [System.Data.SqlDbType]::NVarChar, -1)
				$SqlParameter.Value = $Body

				$SqlParameterList.Add($SqlParameter)
			}

			if ($BodyAsHtml) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@body_format', [System.Data.SqlDbType]::VarChar, 20)
				$SqlParameter.Value = 'HTML'

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('Priority')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@importance', [System.Data.SqlDbType]::VarChar, 6)
				$SqlParameter.Value = $Priority

				$SqlParameterList.Add($SqlParameter)
			}

			if ($PSBoundParameters.ContainsKey('Sensitivity')) {
				$SqlParameter = [Microsoft.Data.SqlClient.SqlParameter]::New('@sensitivity', [System.Data.SqlDbType]::VarChar, 12)
				$SqlParameter.Value = $Sensitivity

				$SqlParameterList.Add($SqlParameter)
			}
			#EndRegion

			$OutSqlParameterList = [System.Collections.Generic.List[Microsoft.Data.SqlClient.SqlParameter]]::New()

			$SqlClientDataSetParameters = @{
				'SqlConnection' = $SqlConnection
				'DatabaseName' = 'msdb'
				'SqlCommandText' = 'dbo.sp_send_dbmail'
				'CommandType' = [System.Data.CommandType]::StoredProcedure
				'SqlParameter' = $SqlParameterList
				'OutSqlParameter' = $OutSqlParameterList
				'CommandTimeout' = 0
			}

			if ($PSCmdlet.ShouldProcess($DataRow.ServerName, 'Send Database Mail')) {
				[void]$(Get-SqlClientDataSet @SqlClientDataSetParameters)

				$DatabaseMailItem = [SqlServerMaintenance.DatabaseMailItem]::New()

				$DatabaseMailItem.SqlInstance = $DataRow.ServerName
				$DatabaseMailItem.MailItemID = $OutSqlParameterList.Where({$_.ParameterName -eq '@mailitem_id'}).Value
				$DatabaseMailItem.Recipients = $MailTo
				$DatabaseMailItem.Subject = $Subject

				$DatabaseMailItem
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SqlServerInstance -SqlConnection $SqlConnection
			}
		}
	}

	end {
	}
}

function Set-SqlServerMaintenanceConfiguration {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Low'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[SqlServerMaintenanceSetting]$SettingName
	)

	DynamicParam {
		$RuntimeDefinedParameterDictionary = [System.Management.Automation.RuntimeDefinedParameterDictionary]::New()

		if ($PSBoundParameters.ContainsKey('SettingName')) {
			switch ($PSBoundParameters['SettingName']) {
				'SmtpSettings' {
					# SmtpDeliveryMethod

					#Region SmtpServer
					$ParameterName = 'SmtpServer'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network'

					$AttributeCollection.Add($ParameterAttribute)

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network-Credential'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateNotNullOrEmptyAttribute = [System.Management.Automation.ValidateNotNullOrEmptyAttribute]::New()

					$AttributeCollection.Add($ValidateNotNullOrEmptyAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region SmtpPort
					$ParameterName = 'SmtpPort'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network'

					$AttributeCollection.Add($ParameterAttribute)

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network-Credential'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New(1, 65535)

					$AttributeCollection.Add($ValidateRangeAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [int], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region UseTls
					$ParameterName = 'UseTls'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.ParameterSetName = 'Network'

					$AttributeCollection.Add($ParameterAttribute)

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Network-Credential'

					$AttributeCollection.Add($ParameterAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [switch], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region SmtpAuthenticationMethod
					$ParameterName = 'SmtpAuthenticationMethod'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Network'

					$AttributeCollection.Add($ParameterAttribute)

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network-Credential'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateSetAttribute = [System.Management.Automation.ValidateSetAttribute]::new('Anonymous', 'Basic')

					$AttributeCollection.Add($ValidateSetAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameter.Value = 'Anonymous'

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region SmtpCredential
					$ParameterName = 'SmtpCredential'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Network-Credential'

					$AttributeCollection.Add($ParameterAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [pscredential], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region Thumbprint
					if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
						$ParameterName = 'Thumbprint'

						$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

						$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
						$ParameterAttribute.Mandatory = $true
						$ParameterAttribute.ParameterSetName = 'Network-Credential'

						$AttributeCollection.Add($ParameterAttribute)

						$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

						$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					}
					#EndRegion

					#Region CertificatePath
					if ($PSVersionTable.PSEdition -eq 'Core' -and $PSVersionTable.Platform -eq 'Unix') {
						$ParameterName = 'CertificatePath'

						$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

						$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
						$ParameterAttribute.Mandatory = $true
						$ParameterAttribute.ParameterSetName = 'Network-Credential-Unix'

						$AttributeCollection.Add($ParameterAttribute)

						$AttributeCollection.Add([ValidatePathExists]::New('Leaf'))

						$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

						$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					}
					#EndRegion

					#Region KeyPath
					if ($PSVersionTable.PSEdition -eq 'Core' -and $PSVersionTable.Platform -eq 'Unix') {
						$ParameterName = 'KeyPath'

						$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

						$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
						$ParameterAttribute.Mandatory = $true
						$ParameterAttribute.ParameterSetName = 'Network-Credential-Unix'

						$AttributeCollection.Add($ParameterAttribute)

						$AttributeCollection.Add([ValidatePathExists]::New('Leaf'))

						$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

						$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					}
					#EndRegion

					#Region PickupDirectoryPath
					$ParameterName = 'PickupDirectoryPath'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'SpecifiedPickupDirectory'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateScriptAttribute = [System.Management.Automation.ValidateScriptAttribute]::New({Test-Path -LiteralPath $_ -PathType Container})

					$AttributeCollection.Add($ValidateScriptAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}

				'EmailNotification' {
					#Region SenderAddress
					$ParameterName = 'SenderAddress'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.ParameterSetName = 'EmailNotification'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateNotNullOrEmptyAttribute = [System.Management.Automation.ValidateNotNullOrEmptyAttribute]::New()

					$AttributeCollection.Add($ValidateNotNullOrEmptyAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region RecipientAddress
					$ParameterName = 'RecipientAddress'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.ParameterSetName = 'EmailNotification'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateRangeAttribute = [System.Management.Automation.ValidateCountAttribute]::New(1, 10)

					$AttributeCollection.Add($ValidateRangeAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string[]], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}

				'AdminDatabase' {
					#Region DatabaseName
					$ParameterName = 'DatabaseName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'AdminDatabase'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateLengthAttribute = [System.Management.Automation.ValidateLengthAttribute]::New(1, 128)

					$AttributeCollection.Add($ValidateLengthAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region SchemaName
					$ParameterName = 'SchemaName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'AdminDatabase'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateLengthAttribute = [System.Management.Automation.ValidateLengthAttribute]::New(1, 128)

					$AttributeCollection.Add($ValidateLengthAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}
				'Statistics' {
					#Region StatisticName
					$ParameterName = 'StatisticsName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Statistics'

					$AttributeCollection.Add($ParameterAttribute)

					$ArgumentCompleterAttribute = [System.Management.Automation.ArgumentCompleterAttribute]::New([ModuleArgumentCompleter])

					$attributeCollection.Add($ArgumentCompleterAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region TableName
					$ParameterName = 'TableName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Statistics'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateLengthAttribute = [System.Management.Automation.ValidateLengthAttribute]::New(1, 128)

					$AttributeCollection.Add($ValidateLengthAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region RetentionInDays
					$ParameterName = 'RetentionInDays'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Statistics'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New([System.Management.Automation.ValidateRangeKind]::Positive)

					$AttributeCollection.Add($ValidateRangeAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [int], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}
				'Tests' {
					#Region TestName
					$ParameterName = 'TestName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'Tests'

					$AttributeCollection.Add($ParameterAttribute)

					$ArgumentCompleterAttribute = [System.Management.Automation.ArgumentCompleterAttribute]::New([ModuleArgumentCompleter])

					$attributeCollection.Add($ArgumentCompleterAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region TableName
					$ParameterName = 'TableName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Tests'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateLengthAttribute = [System.Management.Automation.ValidateLengthAttribute]::New(1, 128)

					$AttributeCollection.Add($ValidateLengthAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region RetentionInDays
					$ParameterName = 'RetentionInDays'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $false
					$ParameterAttribute.ParameterSetName = 'Tests'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New([System.Management.Automation.ValidateRangeKind]::Positive)

					$AttributeCollection.Add($ValidateRangeAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [int], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}
				'SqlAgentAlerts' {
					#Region TableName
					$ParameterName = 'TableName'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'SqlAgentAlerts'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateLengthAttribute = [System.Management.Automation.ValidateLengthAttribute]::New(1, 128)

					$AttributeCollection.Add($ValidateLengthAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [string], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion

					#Region RetentionInDays
					$ParameterName = 'RetentionInDays'

					$AttributeCollection = [System.Collections.ObjectModel.Collection[System.Attribute]]::New()

					$ParameterAttribute = [System.Management.Automation.ParameterAttribute]::New()
					$ParameterAttribute.Mandatory = $true
					$ParameterAttribute.ParameterSetName = 'SqlAgentAlerts'

					$AttributeCollection.Add($ParameterAttribute)

					$ValidateRangeAttribute = [System.Management.Automation.ValidateRangeAttribute]::New([System.Management.Automation.ValidateRangeKind]::Positive)

					$AttributeCollection.Add($ValidateRangeAttribute)

					$RuntimeDefinedParameter = [System.Management.Automation.RuntimeDefinedParameter]::New($ParameterName, [int], $AttributeCollection)

					$RuntimeDefinedParameterDictionary.Add($ParameterName, $RuntimeDefinedParameter)
					#EndRegion
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Unknown setting.'),
						'1',
						[System.Management.Automation.ErrorCategory]::InvalidType,
						$PSBoundParameters['SettingName']
					)
				}
			}
		}

		$RuntimeDefinedParameterDictionary
	}

	begin {
		try {
			$NetworkParameterSetNames = @('Network', 'Network-Credential')

			if ($PSBoundParameters['SmtpAuthenticationMethod'] -eq 'Anonymous' -and $PSCmdlet.ParameterSetName -eq 'Network-Credential') {
				throw [System.Management.Automation.ErrorRecord]::New(
					[Exception]::New('SmtpAuthenticationMethod cannot be Anonymous when using SmtpCredential and Thumbprint parameters.'),
					'3',
					[System.Management.Automation.ErrorCategory]::InvalidArgument,
					$PSBoundParameters['SmtpAuthenticationMethod']
				)
			}
		}
		catch {
			throw $_
		}
	}

	process {
		try {
			switch ($SettingName) {
				'SMTPSettings' {
					if ($PSCmdlet.ParameterSetName -in $NetworkParameterSetNames) {
						$Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod = 'Network'

						$Script:PSMConfig.Config.SMTPSettings.Network.SmtpServer = $PSBoundParameters['SmtpServer']
						$Script:PSMConfig.Config.SMTPSettings.Network.SmtpPort = $PSBoundParameters['SmtpPort'].ToString()

						if ($PSBoundParameters['UseTls']) {
							$Script:PSMConfig.Config.SMTPSettings.Network.UseTls = 'True'
						} else {
							$Script:PSMConfig.Config.SMTPSettings.Network.UseTls = 'False'
						}

						if ($PSBoundParameters['SmtpAuthenticationMethod'] -eq 'Basic') {
							$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method = 'Basic'

							$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpUsername = $PSBoundParameters['SmtpCredential'].UserName

							if ($PSVersionTable.PSEdition -eq 'Desktop' -or $PSVersionTable.Platform -eq 'Win32NT') {
								$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.Thumbprint = $PSBoundParameters['Thumbprint']

								$SecureStringParameters = @{
									'Password' = $PSBoundParameters['SmtpCredential'].Password
									'Thumbprint' = $PSBoundParameters['Thumbprint']
								}
							} else {
								$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.CertificatePath = $PSBoundParameters['CertificatePath']
								$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.KeyPath = $PSBoundParameters['KeyPath']

								$SecureStringParameters = @{
									'Password' = $PSBoundParameters['SmtpCredential'].Password
									'CertificatePath' = $PSBoundParameters['CertificatePath']
									'KeyPath' = $PSBoundParameters['KeyPath']
								}

								Write-Warning 'The protection of SMTP password using certificate-based encryption on non-Windows platforms relies on the security of the certificate and key files. Ensure that appropriate file system permissions are set to restrict access to these files.'
							}

							$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.SmtpPassword.EncryptedBase64String = Export-SecureString @SecureStringParameters
						} else {
							$Script:PSMConfig.Config.SMTPSettings.Network.SmtpAuthentication.Method = 'Anonymous'
						}
					} else {
						$Script:PSMConfig.Config.SMTPSettings.SmtpDeliveryMethod = $PSCmdlet.ParameterSetName
						$Script:PSMConfig.Config.SMTPSettings.PickupDirectory.Path = $PSBoundParameters['PickupDirectoryPath']
					}
				}
				'EmailNotification' {
					if ($PSBoundParameters.ContainsKey('SenderAddress')) {
						$Script:PSMConfig.Config.EmailNotification.SenderAddress = $PSBoundParameters['SenderAddress']
					}

					if ($PSBoundParameters.ContainsKey('RecipientAddress')) {
						$XmlNode = $Script:PSMConfig.SelectNodes('//Config/EmailNotification/Recipients')

						$XmlNode.RemoveAll()

						foreach ($Recipient in $PSBoundParameters['RecipientAddress']) {
							$Element = $Script:PSMConfig.CreateElement('Recipient')
							$Element.InnerText = $Recipient

							[void]$Script:PSMConfig.SelectNodes('//Config/EmailNotification/Recipients').AppendChild($Element)
						}
					}
				}
				'AdminDatabase' {
					$Script:PSMConfig.Config.AdminDatabase.DatabaseName = $PSBoundParameters['DatabaseName']

					if ($PSBoundParameters['SchemaName']) {
						$Script:PSMConfig.Config.AdminDatabase.SchemaName = $PSBoundParameters['SchemaName']
					}
				}
				'Statistics' {
					if ($PSBoundParameters['TableName']) {
						$Script:PSMConfig.Config.AdminDatabase.Statistics."$($PSBoundParameters['StatisticName'])".TableName = $PSBoundParameters['TableName']
					}

					if ($PSBoundParameters['RetentionInDays']) {
						$Script:PSMConfig.Config.AdminDatabase.Statistics."$($PSBoundParameters['StatisticName'])".RetentionDays = $PSBoundParameters['RetentionInDays'].ToString()
					}
				}
				'Tests' {
					if ($PSBoundParameters['TableName']) {
						$Script:PSMConfig.Config.AdminDatabase.Tests."$($PSBoundParameters['TestName'])".TableName = $PSBoundParameters['TableName']
					}

					if ($PSBoundParameters['RetentionInDays']) {
						$Script:PSMConfig.Config.AdminDatabase.Tests."$($PSBoundParameters['TestName'])".RetentionDays = $PSBoundParameters['RetentionInDays'].ToString()
					}
				}
				'SqlAgentAlerts' {
					if ($PSBoundParameters['TableName']) {
						$Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.TableName = $PSBoundParameters['TableNames']
					}

					if ($PSBoundParameters['RetentionInDays']) {
						$Script:PSMConfig.Config.AdminDatabase.SqlAgentAlerts.RetentionDays = $PSBoundParameters['RetentionInDays'].ToString()
					}
				}
				Default {
					throw [System.Management.Automation.ErrorRecord]::New(
						[Exception]::New('Unknown setting.'),
						'2',
						[System.Management.Automation.ErrorCategory]::InvalidType,
						$SettingName
					)
				}
			}

			if ($PSCmdlet.ShouldProcess($SettingName, 'Update Configuration')) {
				$Script:PSMConfig.Save($Script:ConfigurationFile)
			}
		}
		catch {
			throw $_
		}
	}

	end {
	}
}

function Switch-SqlInstanceTDECertificate {
	<#
	.EXTERNALHELP
	SqlServerMaintenance-Help.xml
	#>

	[System.Diagnostics.DebuggerStepThrough()]

	[CmdletBinding(
		PositionalBinding = $false,
		SupportsShouldProcess = $true,
		ConfirmImpact = 'Medium',
		DefaultParameterSetName = 'ServerInstance'
	)]

	[OutputType([System.Void])]

	param (
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_CertificateName'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_NewCertificate'
		)]
		[ValidateLength(1,128)]
		[string]$ServerInstance,

		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_CertificateName'
		)]
		[Parameter(
			Mandatory = $true,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_NewCertificate'
		)]
		[Microsoft.SqlServer.Management.Smo.Server]$SmoServerObject,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false
		)]
		[ValidateLength(1,128)]
		[string[]]$DatabaseName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_CertificateName'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_CertificateName'
		)]
		[string]$CertificateName,

		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'ServerInstance_NewCertificate'
		)]
		[Parameter(
			Mandatory = $false,
			ValueFromPipeline = $false,
			ValueFromPipelineByPropertyName = $false,
			ParameterSetName = 'SmoServerObject_NewCertificate'
		)]
		[switch]$NewCertificate
	)

	begin {
		try {
			$ServerInstanceParameterSets = @('ServerInstance', 'ServerInstance_CertificateName', 'ServerInstance_NewCertificate')

			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				$SmoServerParameters = @{
					'ServerInstance' = $ServerInstance
					'DatabaseName' = 'master'
				}

				$SmoServerObject = Connect-SmoServer @SmoServerParameters
			}

			$AGReplicaList = [System.Collections.Generic.List[string]]::New()

			if (-not [string]::IsNullOrEmpty($SmoServerObject.ClusterName)) {
				$AvailabilityGroups = $SmoServerObject.AvailabilityGroups.where({$_.IsDistributedAvailabilityGroup -eq $false})

				foreach ($Replica in $AvailabilityGroups.AvailabilityReplicas) {
					if ($AGReplicaList.Contains($Replica.EndpointUrl)) {
						continue
					}

					$AGReplicaList.Add([System.Text.RegularExpressions.Regex]::Match($Replica.EndpointUrl, '(?<=:\/\/)[^:\/]+').Value)
				}
			}

			$DatabaseObject = Get-SmoDatabaseObject -SmoServerObject $SmoServerObject -DatabaseName 'master'

			if ($PSBoundParameters.ContainsKey('CertificateName')) {
				$Certificate = Get-SmoDatabaseCertificate -DatabaseObject $DatabaseObject -CertificateName $CertificateName

				if ($null -eq $Certificate) {
					throw [System.Management.Automation.ErrorRecord]::New(
						[System.ArgumentException]::New('Certificate not found.'),
						'1',
						[System.Management.Automation.ErrorCategory]::ObjectNotFound,
						$CertificateName
					)
				}
			} else {
				$Certificates = $(Get-SmoDatabaseCertificate -DatabaseObject $DatabaseObject).where({$_.Subject -eq 'TDE Certificate' -and $_.ExpirationDate -gt $([DateTime]::Now)})

				if ($Certificates.Count -eq 0 -or $NewCertificate) {
					$Timestamp = $([DateTime]::Now).ToUniversalTime().ToString('yyyyMMddHHmmss')

					if ([string]::IsNullOrEmpty($SmoServerObject.ClusterName)) {
						$CertificateName = [string]::Format('TDE_{0}_{1}', $SmoServerObject.NetName, $Timestamp)
					} else {
						$CertificateName = [string]::Format('TDE_{0}_{1}', $SmoServerObject.ClusterName, $Timestamp)
					}

					$Certificate = $null
				} else {
					$Certificate = Sort-Object -InputObject $Certificates -Property 'ExpirationDate' -Descending | Select-Object -First 1

					$CertificateName = $Certificate.Name
				}
			}

			$SmoServerObject.Databases.Refresh()
		}
		catch {
			throw $_
		}
	}

	process {
		try {
			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				$Databases = $SmoServerObject.Databases.where({$_.Name -in $DatabaseName})
			} else {
				$Databases = $SmoServerObject.Databases
			}

			$Databases = $Databases.where({$_.Status -eq 'Normal' -and $_.ReadOnly -eq $false -and $_.IsUpdateable -eq $true -and $_.Name -ne 'tempdb' -and $null -ne $_.DatabaseEncryptionKey.EncryptorName})

			if ($SmoServerObject.IsHadrEnabled) {
				$Databases = $Databases.where({$_.IsAccessible -eq $true})
			}

			if ($PSBoundParameters.ContainsKey('DatabaseName')) {
				if ($Databases.Count -eq 0) {
					$Collection = $DatabaseName
				} else{
					$Collection = $DatabaseName.where({$_ -NotIn $Databases.Name})
				}

				foreach ($Item in $Collection) {
					Write-Warning "Unable to switch TDE certificate on database ""$Item"".  Database does not exist or database not accessible on SQL server instance $ServerInstance."
				}
			}

			if ($null -eq $Certificate) {
				Write-Verbose 'Creating certificate.'

				if ($PSCmdlet.ShouldProcess($DatabaseObject.Name, 'Create certificate')) {
					[void]$(New-SmoDatabaseCertificate -DatabaseObject $DatabaseObject -CertificateName $CertificateName -Subject 'TDE Certificate')
				}
			}

			if ($AGReplicaList.Count -gt 0) {
				Write-Verbose 'Exporting Certificate'

				$BaseFileName  = [string]::Format('{0}_{1}', $CertificateName, $([DateTime]::Now).ToUniversalTime().ToString('yyyyMMddHHmmss'))

				$CertificatePath = $(Join-Path2 -Path $SmoServerObject.BackupDirectory -ChildPath $([string]::Format('{0}.{1}', $BaseFileName, 'cer')))
				$PrivateKeyPath = $(Join-Path2 -Path $SmoServerObject.BackupDirectory -ChildPath $([string]::Format('{0}.{1}', $BaseFileName, 'key')))

				$PrivateKeyPassword = [RandomPassword]::Generate(32, 64, $true)

				$SmoDatabaseCertificateParameters = @{
					DatabaseObject = $DatabaseObject
					CertificateName = $CertificateName
					CertificatePath = $CertificatePath
					PrivateKeyPath = $PrivateKeyPath
					PrivateKeyEncryptionPassword = $PrivateKeyPassword
				}

				if ($PSCmdlet.ShouldProcess($DatabaseObject.Name, 'Export database certificate')) {
					Export-SmoDatabaseCertificate @SmoDatabaseCertificateParameters
				}

				foreach ($AGReplica in $AGReplicaList.where({$_ -ne $SmoServerObject.NetName})) {
					if ($null -ne $(Get-SmoDatabaseCertificate -ServerInstance $AGReplica -DatabaseName 'master' -CertificateName $CertificateName)) {
						continue
					}

					Write-Verbose "$AGReplica - Creating certificate on replica."

					$SmoDatabaseCertificateParameters = @{
						ServerInstance = $AGReplica
						DatabaseName = 'master'
						CertificateName = $CertificateName
						CertificatePath = $CertificatePath
						PrivateKeyPath = $PrivateKeyPath
						PrivateKeyDecryptionPassword = $PrivateKeyPassword
					}

					if ($PSCmdlet.ShouldProcess($AGReplica, 'Importing database certificate')) {
						[void]$(New-SmoDatabaseCertificate @SmoDatabaseCertificateParameters)
					}
				}
			}

			foreach ($Database in $Databases) {
				try {
					Write-Verbose "$($Database.Name) - Changing database encryption key."

					if ($PSCmdlet.ShouldProcess($Database.Name, 'Change database encryption key')) {
						Set-SmoDatabaseEncryptionKey -DatabaseObject $Database -EncryptionType ServerCertificate -EncryptorName $CertificateName
					}
				}
				catch {
					$PSCmdlet.WriteError($_)
				}
			}
		}
		catch {
			throw $_
		}
		finally {
			if ($PSCmdlet.ParameterSetName -in $ServerInstanceParameterSets) {
				Disconnect-SmoServer -SmoServerObject $DatabaseObject.Parent
			}
		}
	}

	end {
	}
}
#EndRegion


if ($PSBoundParameters.ContainsKey('Mode')) {
	if ([string]::IsNullOrWhiteSpace($Mode)) {
		Initialize-ModuleConfiguration
	} else {
		Initialize-ModuleConfiguration -Mode $Mode
	}
} else {
	Initialize-ModuleConfiguration
}


New-Alias -Name New-SqlDatabaseSnapshot -Value Checkpoint-SqlDatabaseSnapshot

#Region Export Module Members
Export-ModuleMember	-Alias New-SqlDatabaseSnapshot
#EndRegion

# SIG # Begin signature block
# MIInywYJKoZIhvcNAQcCoIInvDCCJ7gCAQExDzANBglghkgBZQMEAgEFADB5Bgor
# BgEEAYI3AgEEoGswaTA0BgorBgEEAYI3AgEeMCYCAwEAAAQQH8w7YFlLCE63JNLG
# KX7zUQIBAAIBAAIBAAIBAAIBADAxMA0GCWCGSAFlAwQCAQUABCD/WhKWM0LWQ+kX
# N3+nUlPOyQpH7z2qTS2rrFcnNbnj1KCCINswggWNMIIEdaADAgECAhAOmxiO+dAt
# 5+/bUOIIQBhaMA0GCSqGSIb3DQEBDAUAMGUxCzAJBgNVBAYTAlVTMRUwEwYDVQQK
# EwxEaWdpQ2VydCBJbmMxGTAXBgNVBAsTEHd3dy5kaWdpY2VydC5jb20xJDAiBgNV
# BAMTG0RpZ2lDZXJ0IEFzc3VyZWQgSUQgUm9vdCBDQTAeFw0yMjA4MDEwMDAwMDBa
# Fw0zMTExMDkyMzU5NTlaMGIxCzAJBgNVBAYTAlVTMRUwEwYDVQQKEwxEaWdpQ2Vy
# dCBJbmMxGTAXBgNVBAsTEHd3dy5kaWdpY2VydC5jb20xITAfBgNVBAMTGERpZ2lD
# ZXJ0IFRydXN0ZWQgUm9vdCBHNDCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoC
# ggIBAL/mkHNo3rvkXUo8MCIwaTPswqclLskhPfKK2FnC4SmnPVirdprNrnsbhA3E
# MB/zG6Q4FutWxpdtHauyefLKEdLkX9YFPFIPUh/GnhWlfr6fqVcWWVVyr2iTcMKy
# unWZanMylNEQRBAu34LzB4TmdDttceItDBvuINXJIB1jKS3O7F5OyJP4IWGbNOsF
# xl7sWxq868nPzaw0QF+xembud8hIqGZXV59UWI4MK7dPpzDZVu7Ke13jrclPXuU1
# 5zHL2pNe3I6PgNq2kZhAkHnDeMe2scS1ahg4AxCN2NQ3pC4FfYj1gj4QkXCrVYJB
# MtfbBHMqbpEBfCFM1LyuGwN1XXhm2ToxRJozQL8I11pJpMLmqaBn3aQnvKFPObUR
# WBf3JFxGj2T3wWmIdph2PVldQnaHiZdpekjw4KISG2aadMreSx7nDmOu5tTvkpI6
# nj3cAORFJYm2mkQZK37AlLTSYW3rM9nF30sEAMx9HJXDj/chsrIRt7t/8tWMcCxB
# YKqxYxhElRp2Yn72gLD76GSmM9GJB+G9t+ZDpBi4pncB4Q+UDCEdslQpJYls5Q5S
# UUd0viastkF13nqsX40/ybzTQRESW+UQUOsxxcpyFiIJ33xMdT9j7CFfxCBRa2+x
# q4aLT8LWRV+dIPyhHsXAj6KxfgommfXkaS+YHS312amyHeUbAgMBAAGjggE6MIIB
# NjAPBgNVHRMBAf8EBTADAQH/MB0GA1UdDgQWBBTs1+OC0nFdZEzfLmc/57qYrhwP
# TzAfBgNVHSMEGDAWgBRF66Kv9JLLgjEtUYunpyGd823IDzAOBgNVHQ8BAf8EBAMC
# AYYweQYIKwYBBQUHAQEEbTBrMCQGCCsGAQUFBzABhhhodHRwOi8vb2NzcC5kaWdp
# Y2VydC5jb20wQwYIKwYBBQUHMAKGN2h0dHA6Ly9jYWNlcnRzLmRpZ2ljZXJ0LmNv
# bS9EaWdpQ2VydEFzc3VyZWRJRFJvb3RDQS5jcnQwRQYDVR0fBD4wPDA6oDigNoY0
# aHR0cDovL2NybDMuZGlnaWNlcnQuY29tL0RpZ2lDZXJ0QXNzdXJlZElEUm9vdENB
# LmNybDARBgNVHSAECjAIMAYGBFUdIAAwDQYJKoZIhvcNAQEMBQADggEBAHCgv0Nc
# Vec4X6CjdBs9thbX979XB72arKGHLOyFXqkauyL4hxppVCLtpIh3bb0aFPQTSnov
# Lbc47/T/gLn4offyct4kvFIDyE7QKt76LVbP+fT3rDB6mouyXtTP0UNEm0Mh65Zy
# oUi0mcudT6cGAxN3J0TU53/oWajwvy8LpunyNDzs9wPHh6jSTEAZNUZqaVSwuKFW
# juyk1T3osdz9HNj0d1pcVIxv76FQPfx2CWiEn2/K2yCNNWAcAgPLILCsWKAOQGPF
# mCLBsln1VWvPJ6tsds5vIy30fnFqI2si/xK4VC0nftg62fC2h5b9W9FcrBjDTZ9z
# twGpn1eqXijiuZQwgga0MIIEnKADAgECAhANx6xXBf8hmS5AQyIMOkmGMA0GCSqG
# SIb3DQEBCwUAMGIxCzAJBgNVBAYTAlVTMRUwEwYDVQQKEwxEaWdpQ2VydCBJbmMx
# GTAXBgNVBAsTEHd3dy5kaWdpY2VydC5jb20xITAfBgNVBAMTGERpZ2lDZXJ0IFRy
# dXN0ZWQgUm9vdCBHNDAeFw0yNTA1MDcwMDAwMDBaFw0zODAxMTQyMzU5NTlaMGkx
# CzAJBgNVBAYTAlVTMRcwFQYDVQQKEw5EaWdpQ2VydCwgSW5jLjFBMD8GA1UEAxM4
# RGlnaUNlcnQgVHJ1c3RlZCBHNCBUaW1lU3RhbXBpbmcgUlNBNDA5NiBTSEEyNTYg
# MjAyNSBDQTEwggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQC0eDHTCphB
# cr48RsAcrHXbo0ZodLRRF51NrY0NlLWZloMsVO1DahGPNRcybEKq+RuwOnPhof6p
# vF4uGjwjqNjfEvUi6wuim5bap+0lgloM2zX4kftn5B1IpYzTqpyFQ/4Bt0mAxAHe
# HYNnQxqXmRinvuNgxVBdJkf77S2uPoCj7GH8BLuxBG5AvftBdsOECS1UkxBvMgEd
# gkFiDNYiOTx4OtiFcMSkqTtF2hfQz3zQSku2Ws3IfDReb6e3mmdglTcaarps0wjU
# jsZvkgFkriK9tUKJm/s80FiocSk1VYLZlDwFt+cVFBURJg6zMUjZa/zbCclF83bR
# VFLeGkuAhHiGPMvSGmhgaTzVyhYn4p0+8y9oHRaQT/aofEnS5xLrfxnGpTXiUOeS
# LsJygoLPp66bkDX1ZlAeSpQl92QOMeRxykvq6gbylsXQskBBBnGy3tW/AMOMCZIV
# NSaz7BX8VtYGqLt9MmeOreGPRdtBx3yGOP+rx3rKWDEJlIqLXvJWnY0v5ydPpOjL
# 6s36czwzsucuoKs7Yk/ehb//Wx+5kMqIMRvUBDx6z1ev+7psNOdgJMoiwOrUG2Zd
# SoQbU2rMkpLiQ6bGRinZbI4OLu9BMIFm1UUl9VnePs6BaaeEWvjJSjNm2qA+sdFU
# eEY0qVjPKOWug/G6X5uAiynM7Bu2ayBjUwIDAQABo4IBXTCCAVkwEgYDVR0TAQH/
# BAgwBgEB/wIBADAdBgNVHQ4EFgQU729TSunkBnx6yuKQVvYv1Ensy04wHwYDVR0j
# BBgwFoAU7NfjgtJxXWRM3y5nP+e6mK4cD08wDgYDVR0PAQH/BAQDAgGGMBMGA1Ud
# JQQMMAoGCCsGAQUFBwMIMHcGCCsGAQUFBwEBBGswaTAkBggrBgEFBQcwAYYYaHR0
# cDovL29jc3AuZGlnaWNlcnQuY29tMEEGCCsGAQUFBzAChjVodHRwOi8vY2FjZXJ0
# cy5kaWdpY2VydC5jb20vRGlnaUNlcnRUcnVzdGVkUm9vdEc0LmNydDBDBgNVHR8E
# PDA6MDigNqA0hjJodHRwOi8vY3JsMy5kaWdpY2VydC5jb20vRGlnaUNlcnRUcnVz
# dGVkUm9vdEc0LmNybDAgBgNVHSAEGTAXMAgGBmeBDAEEAjALBglghkgBhv1sBwEw
# DQYJKoZIhvcNAQELBQADggIBABfO+xaAHP4HPRF2cTC9vgvItTSmf83Qh8WIGjB/
# T8ObXAZz8OjuhUxjaaFdleMM0lBryPTQM2qEJPe36zwbSI/mS83afsl3YTj+IQhQ
# E7jU/kXjjytJgnn0hvrV6hqWGd3rLAUt6vJy9lMDPjTLxLgXf9r5nWMQwr8Myb9r
# EVKChHyfpzee5kH0F8HABBgr0UdqirZ7bowe9Vj2AIMD8liyrukZ2iA/wdG2th9y
# 1IsA0QF8dTXqvcnTmpfeQh35k5zOCPmSNq1UH410ANVko43+Cdmu4y81hjajV/gx
# dEkMx1NKU4uHQcKfZxAvBAKqMVuqte69M9J6A47OvgRaPs+2ykgcGV00TYr2Lr3t
# y9qIijanrUR3anzEwlvzZiiyfTPjLbnFRsjsYg39OlV8cipDoq7+qNNjqFzeGxcy
# tL5TTLL4ZaoBdqbhOhZ3ZRDUphPvSRmMThi0vw9vODRzW6AxnJll38F0cuJG7uEB
# YTptMSbhdhGQDpOXgpIUsWTjd6xpR6oaQf/DJbg3s6KCLPAlZ66RzIg9sC+NJpud
# /v4+7RWsWCiKi9EOLLHfMR2ZyJ/+xhCx9yHbxtl5TPau1j/1MIDpMPx0LckTetiS
# uEtQvLsNz3Qbp7wGWqbIiOWCnb5WqxL3/BAPvIXKUjPSxyZsq8WhbaM2tszWkPZP
# ubdcMIIGuTCCBKGgAwIBAgIRAJmjgAomVTtlq9xuhKaz6jkwDQYJKoZIhvcNAQEM
# BQAwgYAxCzAJBgNVBAYTAlBMMSIwIAYDVQQKExlVbml6ZXRvIFRlY2hub2xvZ2ll
# cyBTLkEuMScwJQYDVQQLEx5DZXJ0dW0gQ2VydGlmaWNhdGlvbiBBdXRob3JpdHkx
# JDAiBgNVBAMTG0NlcnR1bSBUcnVzdGVkIE5ldHdvcmsgQ0EgMjAeFw0yMTA1MTkw
# NTMyMThaFw0zNjA1MTgwNTMyMThaMFYxCzAJBgNVBAYTAlBMMSEwHwYDVQQKExhB
# c3NlY28gRGF0YSBTeXN0ZW1zIFMuQS4xJDAiBgNVBAMTG0NlcnR1bSBDb2RlIFNp
# Z25pbmcgMjAyMSBDQTCCAiIwDQYJKoZIhvcNAQEBBQADggIPADCCAgoCggIBAJ0j
# zwQwIzvBRiznM3M+Y116dbq+XE26vest+L7k5n5TeJkgH4Cyk74IL9uP61olRsxs
# U/WBAElTMNQI/HsE0uCJ3VPLO1UufnY0qDHG7yCnJOvoSNbIbMpT+Cci75scCx7U
# sKK1fcJo4TXetu4du2vEXa09Tx/bndCBfp47zJNsamzUyD7J1rcNxOw5g6FJg0Im
# Iv7nCeNn3B6gZG28WAwe0mDqLrvU49chyKIc7gvCjan3GH+2eP4mYJASflBTQ3HO
# s6JGdriSMVoD1lzBJobtYDF4L/GhlLEXWgrVQ9m0pW37KuwYqpY42grp/kSYE4BU
# QrbLgBMNKRvfhQPskDfZ/5GbTCyvlqPN+0OEDmYGKlVkOMenDO/xtMrMINRJS5SY
# +jWCi8PRHAVxO0xdx8m2bWL4/ZQ1dp0/JhUpHEpABMc3eKax8GI1F03mSJVV6o/n
# mmKqDE6TK34eTAgDiBuZJzeEPyR7rq30yOVw2DvetlmWssewAhX+cnSaaBKMEj9O
# 2GgYkPJ16Q5Da1APYO6n/6wpCm1qUOW6Ln1J6tVImDyAB5Xs3+JriasaiJ7P5KpX
# eiVV/HIsW3ej85A6cGaOEpQA2gotiUqZSkoQUjQ9+hPxDVb/Lqz0tMjp6RuLSKAR
# sVQgETwoNQZ8jCeKwSQHDkpwFndfCceZ/OfCUqjxAgMBAAGjggFVMIIBUTAPBgNV
# HRMBAf8EBTADAQH/MB0GA1UdDgQWBBTddF1MANt7n6B0yrFu9zzAMsBwzTAfBgNV
# HSMEGDAWgBS2oVQ5AsOgP46KvPrU+Bym0ToO/TAOBgNVHQ8BAf8EBAMCAQYwEwYD
# VR0lBAwwCgYIKwYBBQUHAwMwMAYDVR0fBCkwJzAloCOgIYYfaHR0cDovL2NybC5j
# ZXJ0dW0ucGwvY3RuY2EyLmNybDBsBggrBgEFBQcBAQRgMF4wKAYIKwYBBQUHMAGG
# HGh0dHA6Ly9zdWJjYS5vY3NwLWNlcnR1bS5jb20wMgYIKwYBBQUHMAKGJmh0dHA6
# Ly9yZXBvc2l0b3J5LmNlcnR1bS5wbC9jdG5jYTIuY2VyMDkGA1UdIAQyMDAwLgYE
# VR0gADAmMCQGCCsGAQUFBwIBFhhodHRwOi8vd3d3LmNlcnR1bS5wbC9DUFMwDQYJ
# KoZIhvcNAQEMBQADggIBAHWIWA/lj1AomlOfEOxD/PQ7bcmahmJ9l0Q4SZC+j/v0
# 9CD2csX8Yl7pmJQETIMEcy0VErSZePdC/eAvSxhd7488x/Cat4ke+AUZZDtfCd8y
# HZgikGuS8mePCHyAiU2VSXgoQ1MrkMuqxg8S1FALDtHqnizYS1bIMOv8znyJjZQE
# Sp9RT+6NH024/IqTRsRwSLrYkbFq4VjNn/KV3Xd8dpmyQiirZdrONoPSlCRxCIi5
# 4vQcqKiFLpeBm5S0IoDtLoIe21kSw5tAnWPazS6sgN2oXvFpcVVpMcq0C4x/CLSN
# e0XckmmGsl9z4UUguAJtf+5gE8GVsEg/ge3jHGTYaZ/MyfujE8hOmKBAUkVa7NMx
# RSB1EdPFpNIpEn/pSHuSL+kWN/2xQBJaDFPr1AX0qLgkXmcEi6PFnaw5T17UdIIn
# A58rTu3mefNuzUtse4AgYmxEmJDodf8NbVcU6VdjWtz0e58WFZT7tST6EWQmx/Oo
# HPelE77lojq7lpsjhDCzhhp4kfsfszxf9g2hoCtltXhCX6NqsqwTT7xe8LgMkH4h
# Vy8L1h2pqGLT2aNCx7h/F95/QvsTeGGjY7dssMzq/rSshFQKLZ8lPb8hFTmiGDJN
# yHga5hZ59IGynk08mHhBFM/0MLeBzlAQq1utNjQprztZ5vv/NJy8ua9AGbwkMWkO
# MIIG4DCCBMigAwIBAgIQQ7s0QZ8qUnHOP66HyvajHjANBgkqhkiG9w0BAQsFADBW
# MQswCQYDVQQGEwJQTDEhMB8GA1UEChMYQXNzZWNvIERhdGEgU3lzdGVtcyBTLkEu
# MSQwIgYDVQQDExtDZXJ0dW0gQ29kZSBTaWduaW5nIDIwMjEgQ0EwHhcNMjYwOTEy
# MjEzNTQ3WhcNMjcwOTEyMjEzNTQ2WjCBhTELMAkGA1UEBhMCVVMxFzAVBgNVBAgM
# DlNvdXRoIENhcm9saW5hMREwDwYDVQQHDAhOZXdiZXJyeTEeMBwGA1UECgwVT3Bl
# biBTb3VyY2UgRGV2ZWxvcGVyMSowKAYDVQQDDCFPcGVuIFNvdXJjZSBEZXZlbG9w
# ZXIgUm9iZXJ0IEVkZXIwggIiMA0GCSqGSIb3DQEBAQUAA4ICDwAwggIKAoICAQC6
# 72ybkWUB620cgb49nkhI4VvtWKABeSD8277f0Jww+/5fKUxoX2vC77QjmaSXU+I9
# LB2YTj8yCSTDVlxIwJoS7KgsIN9P2EC6ehJe9FRI0n2Rt33/VlRY8kuSh2XsIVGg
# i6Y3RooWVjVmYCAOXuV5zrqjGY1P72nrSIekxcGCTo1Y0nmRwsECCIYn7b3ZM065
# u9b3AtYf3oI4grblWhtY0kbuHNCSeDjpp+qExQgeIs6OpFACJSDASFiDnF8+L+bB
# V+UtUcFbvlu0WpQyblXw9vdN7BEIdqZ/1fxyhjHxqpSuOoTqoZcyDjilXtnMOfWp
# gfgdKPFRc6NHwrmxUyNLAYHOsqBC+bMxamurB1qCJ/16lFbW/YWJRrJsaeA2WaPw
# 8ulkUnZUoP9JgyVE1nwZbhZOgE3YwlVLmBBsAKsRiyJWBYqG1VdaMpfzLYJVNTc8
# 4F/90uC2BvIoafcFfNyc8dIpdd7Ni17JmYuD0+/u1gqUi3p+Qdlk/y+Vgsb1x+0z
# kaMA6CzjFA83szdzwRLFDDnaUOVngyRR8+JLnSNuEw9nNM3G5WWRGBDOkLbwq+NO
# H1gWWAaJJYOlTARrg7ea2JHLl66CBJaaledp2u8hBl1Y5yQTpIkVYx0VPt1Oa7Nq
# kOkXlNjmmlYsZm5pe3fSTBPx5YdUOeIl1sAWXGH/+QIDAQABo4IBeDCCAXQwDAYD
# VR0TAQH/BAIwADA9BgNVHR8ENjA0MDKgMKAuhixodHRwOi8vY2NzY2EyMDIxLmNy
# bC5jZXJ0dW0ucGwvY2NzY2EyMDIxLmNybDBzBggrBgEFBQcBAQRnMGUwLAYIKwYB
# BQUHMAGGIGh0dHA6Ly9jY3NjYTIwMjEub2NzcC1jZXJ0dW0uY29tMDUGCCsGAQUF
# BzAChilodHRwOi8vcmVwb3NpdG9yeS5jZXJ0dW0ucGwvY2NzY2EyMDIxLmNlcjAf
# BgNVHSMEGDAWgBTddF1MANt7n6B0yrFu9zzAMsBwzTAdBgNVHQ4EFgQUCdHvF5Qw
# xL78QY6vfJNPC89uTWEwSwYDVR0gBEQwQjAIBgZngQwBBAEwNgYLKoRoAYb2dwIF
# AQQwJzAlBggrBgEFBQcCARYZaHR0cHM6Ly93d3cuY2VydHVtLnBsL0NQUzATBgNV
# HSUEDDAKBggrBgEFBQcDAzAOBgNVHQ8BAf8EBAMCB4AwDQYJKoZIhvcNAQELBQAD
# ggIBADGvhUwApFlOiMwxr4muEgH+EK8xGwyw7qZGQZYdHQZV7E6ev+4i0u2ywMbF
# H0XcYpaB4xubprYIGbltJhIXoIM+BmIB6mgzgAtKMJBIWMECnACZKPAWPJ5vp3Xu
# GLCg0gwQGZEKJInwEFLzplH3G5g8hTO8KSLmWLVWoWHTTA3WI4LgTf/XRs3QYqur
# bB1gWRWa+vx8J/4I6znbpnpRDxy/jCYh9qtv21Dk3BovIPnfaj50JOWJhWeongQ6
# Dgd4/FZhM/U1Fj/g1W7WDMal9q43MABwmrHPbxrIEK1V5vXwAhK1m9eSaZ8bqbeA
# SId0wOYzIyEziquoO5TCdf/lSi8nD4BIm2E+h738pLQXWvr6tYWyvqaUN0uk5f27
# NsXlVRYp8EUZPP83BJMaQJFgTsYPMeZejAndk3nuqPVGeCL6WW90M7eK5sPbTAmW
# WrSnYFx4pgnMR3X3s14074ytJ3o3ycKa0bxjhMcoCTfMDmV7jUUhATpW8iZ2/E4b
# +0s7DmbN37VsBngsj04vMyVxhcNLSwdFDTQEgkEwHccChlw0anfoZJ7Xui4x5RSr
# j3rOyyrf7mFYIpsbDYjVxBo5/JVJuu5h2+BRxY9MLoSMknm391tCI7aVC/XTl/zW
# rX1kJeCx0nYBnZnmjWCRrCXWOX5V8QaLAnK/R6durGeXnlo3MIIG7TCCBNWgAwIB
# AgIQCE/cM09+RU7bww+P+ZIYNTANBgkqhkiG9w0BAQsFADBpMQswCQYDVQQGEwJV
# UzEXMBUGA1UEChMORGlnaUNlcnQsIEluYy4xQTA/BgNVBAMTOERpZ2lDZXJ0IFRy
# dXN0ZWQgRzQgVGltZVN0YW1waW5nIFJTQTQwOTYgU0hBMjU2IDIwMjUgQ0ExMB4X
# DTI2MDgwNTAwMDAwMFoXDTM3MTEwNDIzNTk1OVowYzELMAkGA1UEBhMCVVMxFzAV
# BgNVBAoTDkRpZ2lDZXJ0LCBJbmMuMTswOQYDVQQDEzJEaWdpQ2VydCBTSEEyNTYg
# UlNBNDA5NiBUaW1lc3RhbXAgUmVzcG9uZGVyIDIwMjYgMTCCAiIwDQYJKoZIhvcN
# AQEBBQADggIPADCCAgoCggIBALZ7pvLJ/s1K+NSbTGWz/TjGMPh8CQ6RucZCLv5a
# nHzWJjF/NWJrFIhy24fcpKXlgRiky4WAawDfU3YP0BMxt9l3Dm5oCG5Z69AqEN1k
# gHg2epx+l+lZBcmJCcN0ASURML5uFIS80sZsDwO3BSkUxDjLJhBI+qiZP3aixAC/
# qEGLjsBNlLol9VZ7pfGEXiMlneJIC5/YKuizVzNFKZZEeoy/0B8Zm+nzKBgSWG52
# lCO1w+nCg6XpCtklTJXeIg283hw7TmmsZXR+SMbjbrEOvZ3fP2VxIgeR28Y90ZSt
# d3F9VuA5RVynb/whITPAo9b75Zr4Ta6Mj3URm26QZYMn/FnbuTegcoRcFEZ9FOqM
# 5T6MTdtr/n74lIT/ug0eeOzmZ6QTFg33otX+bFRsIolvykE1jive4PuESaT8zzVe
# FWDAMDtozNgLctkGD1ZjkEyZtJrLl5ya0m5doH/ScpaZCZVl6pNUOCybMc/kxC6E
# AmSJY24L0yYKD1Nkddsnb/ItVKi/2nXpQNMu1PT5prW83vV8d67WowuUs0HdY4H8
# AMLGvdL/WHEj3ZnqMqAQQP9u3Ai9t+5eQ02GDwy0ODjdzi0xlp70W+ow63/0++YD
# EX1M0iwgUHwbrJvfpklkZQvw3+kv3vUPItdwroczk9icflf55W1zOEKAcJVAIXpc
# MCU9AgMBAAGjggGVMIIBkTAMBgNVHRMBAf8EAjAAMB0GA1UdDgQWBBQUyWOKMC7U
# SvtulPPm40B+9ezN4jAfBgNVHSMEGDAWgBTvb1NK6eQGfHrK4pBW9i/USezLTjAO
# BgNVHQ8BAf8EBAMCB4AwFgYDVR0lAQH/BAwwCgYIKwYBBQUHAwgwgZUGCCsGAQUF
# BwEBBIGIMIGFMCQGCCsGAQUFBzABhhhodHRwOi8vb2NzcC5kaWdpY2VydC5jb20w
# XQYIKwYBBQUHMAKGUWh0dHA6Ly9jYWNlcnRzLmRpZ2ljZXJ0LmNvbS9EaWdpQ2Vy
# dFRydXN0ZWRHNFRpbWVTdGFtcGluZ1JTQTQwOTZTSEEyNTYyMDI1Q0ExLmNydDBf
# BgNVHR8EWDBWMFSgUqBQhk5odHRwOi8vY3JsMy5kaWdpY2VydC5jb20vRGlnaUNl
# cnRUcnVzdGVkRzRUaW1lU3RhbXBpbmdSU0E0MDk2U0hBMjU2MjAyNUNBMS5jcmww
# IAYDVR0gBBkwFzAIBgZngQwBBAIwCwYJYIZIAYb9bAcBMA0GCSqGSIb3DQEBCwUA
# A4ICAQCNxTphHp1SCt+ZrAmAfn0oQLFr0mLywSLaDXQIENoyKqxrFbJblzCVP/pk
# XmwXOdrOpWygLzlT12os5ipDCy35RBCg2UMeApEtrfGhz45F4Wt4WGdNdIbRWt3Y
# TYJmpR+b7lr4d7Uwn+H600u4D7RnOGf8Wj4UNgAdZkfHhHv1mx9EVh71SJelcEN/
# oORSjXzdjfw1iZH9d8Nh/thn6hH23d+VsPAr6GAYyzSA02nXD1nYLI7Ijmiv+xLC
# iYC41DSFYL3GhTiy0PxpawPtGRyaBVGzq+UiTfM8pD7KVyF5aQyWP4KhVGUUTnmm
# /RlYJoW3TiXA/+t0YcT2oRVBm3JETjajHug2AL+v5jhtKVnd3D0rbHXEu27o+Q8p
# 4sEWPMqKDB+qbceb6T/6WcwTwXmQ9lOCLLYcsQeSWmvKqzpAec9etE14jOQAzLKW
# dE3w/TCaKtLRaRT7LCkRYVnhA2D73FLje1O5b3HR5eHs0NzU/+xX7NbEdcofy0W3
# Wdwd1XOqtlpg/JgwtKfZM5dqO94lbUveOiJBI+xZEbGRsMNbXmMREUTgu+Oca7Y7
# 3MPWcslIx2VhkSKSXjDbD6rgg39H5Mh7QfieAIjWagkJNt68Yfim6cjEzVSiLSeZ
# fdkr5dtFPTW6jATlWJdYeeDRGCyatf8R1hSjzSvdN8yWQPT9gzGCBkYwggZCAgEB
# MGowVjELMAkGA1UEBhMCUEwxITAfBgNVBAoTGEFzc2VjbyBEYXRhIFN5c3RlbXMg
# Uy5BLjEkMCIGA1UEAxMbQ2VydHVtIENvZGUgU2lnbmluZyAyMDIxIENBAhBDuzRB
# nypScc4/rofK9qMeMA0GCWCGSAFlAwQCAQUAoIGEMBgGCisGAQQBgjcCAQwxCjAI
# oAKAAKECgAAwGQYJKoZIhvcNAQkDMQwGCisGAQQBgjcCAQQwHAYKKwYBBAGCNwIB
# CzEOMAwGCisGAQQBgjcCARUwLwYJKoZIhvcNAQkEMSIEIPdLNEa2GIoUUcFuPpdk
# JNz79k+rygQ7cpRG9zSKtBpQMA0GCSqGSIb3DQEBAQUABIICADc0kxHTOrDQFQ84
# BFYV2/PUYpTjfiaUZodCIhXOvEihby85as6TqmAC17Qry9h+UbyavXcah3vukG4Z
# KVRV2MFj/SrF0MXH9CAVP2FZI70Fe7Tu2QzhzmS+s0AChgOv77CF62xXASafxV/f
# y7jihJdPgsFh8WEUVfpP52TdPpZ7xV1LT6t68OKNlxYVojtFjqA6h+QPHcNk+WTm
# cITP3DdQD9P8zt6J7DNFhamF953EMfpcTcy88FpQuChUEtIJ4rQy5DnMakV8WU3c
# pJccUevwYDijB5te/KTfB+B+Q9AsrTyvJHDSc3PmDE4o4J1P4NdC5kTOpDbC9J/F
# gDlQK/YvhcpbNVJNHjCx+ziAZ1iRv7lyyywMCT84kHvjBOOCLLuRAcG9vMfyMTV+
# bvTRmzlB49Uo69ChkR9P+Sb62ROr1BNoZxSYBm6PK+CoEzvK7eHTgdmrXp44YbDH
# Uk/M66Gl3Dy3srgRKvjDybsoWd2lsSqEn/M+uqy8nbB/qooeFd5WaXYqvJzZ+bt8
# 7ThoK6MZSBxXo7JH0U2eGEfqGs2PGVXbCehckhww0eUIbcmoOuECnZl4nEmThA97
# wEtv1izOv0Ji0NL6YQaJ4+AY2Nd9q/+uxezzJi4R7vEwHxIROGEiI58vo8bhGqVK
# GW2yp4I62/L95Bk82vMZdBe7dzegoYIDJjCCAyIGCSqGSIb3DQEJBjGCAxMwggMP
# AgEBMH0waTELMAkGA1UEBhMCVVMxFzAVBgNVBAoTDkRpZ2lDZXJ0LCBJbmMuMUEw
# PwYDVQQDEzhEaWdpQ2VydCBUcnVzdGVkIEc0IFRpbWVTdGFtcGluZyBSU0E0MDk2
# IFNIQTI1NiAyMDI1IENBMQIQCE/cM09+RU7bww+P+ZIYNTANBglghkgBZQMEAgEF
# AKBpMBgGCSqGSIb3DQEJAzELBgkqhkiG9w0BBwEwHAYJKoZIhvcNAQkFMQ8XDTI2
# MTIxNTA0MDczMVowLwYJKoZIhvcNAQkEMSIEIEu9uQUOB+4GUC3Uc1gXt2BfVwkx
# /MGSaXfjMlN/j08aMA0GCSqGSIb3DQEBAQUABIICAIrmPbHLVBA2EOCbCix0+9u6
# wlZZBL/Oy+VpRBXWWUYy09u3cvxoBTBDnOrbCsSSsStYg3P8bhGzmILOrCLoAURp
# 45PgYKIgTr0SRhhTeHnQguUhPn/F1Lhtpm5OnFegJsudFQoWCPWmuxLqXWSmyFsV
# In2mlfYTg6ohNdOk4WnqifXth9GM7HXqHxhV/yA6spjWMPmagORJv/sVgpFcdShP
# GGo8xCTJd6eaIPbXMWOu19y2BAK0/7Pe/BCyi6vp+4Rnk/CNSTMSNFpFKUp6AdCE
# HOIHtAIyMYnMj5qNk4W+6EPfIN0Q0Ff8Idl53ZcHAcdstrcQ0WaO64FtFvZfgd6K
# ZAbvaP1lfC+JJFPMQuQbF08Qczcjpf+PXpoTsUeMCfjmJuRBKKfJyJ4LSltXfAeU
# qW9HEZDE6e8DEjPKEKY64OkzBnkDGjM4zvbIYEex563ZWBdN9BXzIJmUBMsZBq+S
# SdHW/aNC44I/+L9+Nw7o7Z+mLMnwRCN8FvFeSdbEiM6bgXN2xj1SvagXO/WFcuHy
# ghgmjCEgbEXH621bF9mZIvWhIU8HBODpC/bhmtk+HXo2T2jYSo+v/yDUXOvH3TF9
# LLRFfn9IoGy/ENPp/vSONWBoN8OYYnCtwRTm1LzyatmE0P7bn3dbgn49XdsWODDa
# wHncfO8ttaTOYSm2OaKz
# SIG # End signature block
