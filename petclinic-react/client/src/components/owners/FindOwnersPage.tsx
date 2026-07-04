import * as React from 'react';

import { Link } from 'react-router';
import { IOwner, IRouterContext } from '../../types';
import { url } from '../../util';

import OwnersTable from './OwnersTable';

interface IFindOwnersPageProps {
  location: HistoryModule.Location;
}

interface IFindOwnersPageState {
  owners?: IOwner[];
  filter?: string;
}

const getFilterFromLocation = (location) => {
  return location.query ? (location.query as any).lastName : null;
};

const DEBOUNCE_MS = 200;

export default class FindOwnersPage extends React.Component<IFindOwnersPageProps, IFindOwnersPageState> {
  context: IRouterContext;
  debounceTimer: number | null = null;
  abortController: AbortController | null = null;

  static contextTypes = {
    router: React.PropTypes.object.isRequired
  };

  constructor(props) {
    super(props);

    this.onFilterChange = this.onFilterChange.bind(this);

    this.state = {
      filter: getFilterFromLocation(props.location),
      owners: []
    };
  }

  componentDidMount() {
    const { filter } = this.state;

    if (typeof filter === 'string') {
      this.fetchData(filter);
    }
  }

  componentWillReceiveProps(nextProps: IFindOwnersPageProps) {
    const filter = getFilterFromLocation(nextProps.location);

    this.setState({ filter });
    this.fetchData(filter);
  }

  componentWillUnmount() {
    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
    }

    if (this.abortController) {
      this.abortController.abort();
    }
  }

  onFilterChange(event) {
    const filter = event.target.value as string;

    // Update the textbox immediately
    this.setState({ filter });

    if (this.debounceTimer) {
      clearTimeout(this.debounceTimer);
    }

    this.debounceTimer = window.setTimeout(() => {
      this.debounceTimer = null;

      this.context.router.replace({
        pathname: '/owners/list',
        query: {
          lastName: filter || ''
        }
      });
    }, DEBOUNCE_MS);
  }

  fetchData(filter: string) {
    const query = filter ? encodeURIComponent(filter) : '';
    const requestUrl = url(`api/owners?lastName=${query}`);

    // Cancel previous request
    if (this.abortController) {
      this.abortController.abort();
    }

    this.abortController = new AbortController();

    fetch(requestUrl, {
      signal: this.abortController.signal
    })
      .then(response => {
        if (response.status === 404) {
          return [];
        }

        if (!response.ok) {
          throw new Error(`HTTP ${response.status}: ${response.statusText}`);
        }

        return response.json();
      })
      .then(owners => {
        this.abortController = null;
        this.setState({ owners });
      })
      .catch(error => {
        if (error.name === 'AbortError') {
          return;
        }

        this.abortController = null;

        console.error('Failed to fetch owners:', error);

        this.setState({
          owners: []
        });
      });
  }

  render() {
    const { filter, owners } = this.state;

    return (
      <span>
        <section>
          <h2>Find Owners</h2>
          <form className='form-horizontal' action='javascript:void(0)'>
            <div className='form-group'>
              <div className='control-group' id='lastName'>
                <label className='col-sm-2 control-label'>
                  Last name
                </label>
                <div className='col-sm-10'>
                  <input
                    className='form-control'
                    name='filter'
                    value={filter || ''}
                    onChange={this.onFilterChange}
                    size={30}
                    maxLength={80}
                  />
                </div>
              </div>
            </div>
          </form>
        </section>
        <OwnersTable owners={owners} />
        <Link className='btn btn-default' to='/owners/new'>
          Add Owner
        </Link>
      </span>
    );
  }
}